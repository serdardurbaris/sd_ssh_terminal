use std::path::PathBuf;
use std::sync::{Mutex, OnceLock};
use std::time::{SystemTime, UNIX_EPOCH};

use aes_gcm::aead::Aead;
use aes_gcm::{Aes256Gcm, KeyInit};
use anyhow::{anyhow, Context};
use argon2::Argon2;
use rusqlite::{params, Connection, OptionalExtension};
use zeroize::Zeroizing;

const VERIFIER_PLAINTEXT: &[u8] = b"sd_ssh_terminal_vault_v1";

static MASTER_KEY: OnceLock<Mutex<Option<Zeroizing<[u8; 32]>>>> = OnceLock::new();

fn master_key_slot() -> &'static Mutex<Option<Zeroizing<[u8; 32]>>> {
    MASTER_KEY.get_or_init(|| Mutex::new(None))
}

pub struct VaultStatus {
    pub is_initialized: bool,
    pub is_unlocked: bool,
    pub has_recovery_key: bool,
    pub db_path: String,
}

pub struct VaultRecord {
    pub id: String,
    pub json: String,
}

fn vault_db_path() -> anyhow::Result<PathBuf> {
    let base = dirs::data_dir().ok_or_else(|| anyhow!("Could not resolve OS data directory"))?;
    let dir = base.join("sd_ssh_terminal");
    if !dir.exists() {
        std::fs::create_dir_all(&dir)?;
        #[cfg(unix)]
        {
            use std::os::unix::fs::PermissionsExt;
            let _ = std::fs::set_permissions(&dir, std::fs::Permissions::from_mode(0o700));
        }
    }
    Ok(dir.join("vault.db"))
}

fn open_db() -> anyhow::Result<(Connection, PathBuf)> {
    let path = vault_db_path()?;
    let conn = Connection::open(&path)
        .with_context(|| format!("Failed to open SQLite vault at {}", path.display()))?;
    #[cfg(unix)]
    {
        use std::os::unix::fs::PermissionsExt;
        if path.exists() {
            let _ = std::fs::set_permissions(&path, std::fs::Permissions::from_mode(0o600));
        }
    }
    conn.execute_batch(
        "CREATE TABLE IF NOT EXISTS vault_meta (
            key TEXT PRIMARY KEY,
            value BLOB NOT NULL
        );
        CREATE TABLE IF NOT EXISTS vault_records (
            kind TEXT NOT NULL,
            id TEXT NOT NULL,
            nonce BLOB NOT NULL,
            ciphertext BLOB NOT NULL,
            updated_at INTEGER NOT NULL,
            PRIMARY KEY (kind, id)
        );",
    )?;
    Ok((conn, path))
}

fn derive_key(password: &str, salt: &[u8]) -> anyhow::Result<Zeroizing<[u8; 32]>> {
    let mut key = Zeroizing::new([0u8; 32]);
    Argon2::default()
        .hash_password_into(password.as_bytes(), salt, &mut *key)
        .map_err(|e| anyhow!("Key derivation failed: {e}"))?;
    Ok(key)
}

fn encrypt_bytes(key: &[u8; 32], plaintext: &[u8]) -> anyhow::Result<([u8; 12], Vec<u8>)> {
    let mut nonce_bytes = [0u8; 12];
    getrandom::fill(&mut nonce_bytes).map_err(|e| anyhow!("RNG error: {e}"))?;
    let cipher = Aes256Gcm::new(&(*key).into());
    let ciphertext = cipher
        .encrypt(&nonce_bytes.into(), plaintext)
        .map_err(|e| anyhow!("Encryption failed: {e}"))?;
    Ok((nonce_bytes, ciphertext))
}

fn decrypt_bytes(key: &[u8; 32], nonce: &[u8], ciphertext: &[u8]) -> anyhow::Result<Vec<u8>> {
    if nonce.len() != 12 {
        return Err(anyhow!("Invalid nonce length"));
    }
    let mut nonce_arr = [0u8; 12];
    nonce_arr.copy_from_slice(nonce);
    let cipher = Aes256Gcm::new(&(*key).into());
    cipher
        .decrypt(&nonce_arr.into(), ciphertext)
        .map_err(|_| anyhow!("Decryption failed"))
}

fn current_key() -> anyhow::Result<Zeroizing<[u8; 32]>> {
    let guard = master_key_slot()
        .lock()
        .map_err(|_| anyhow!("Vault key lock poisoned"))?;
    guard
        .as_ref()
        .map(|k| Zeroizing::new(**k))
        .ok_or_else(|| anyhow!("Vault is locked"))
}

fn get_meta(conn: &Connection, key: &str) -> anyhow::Result<Option<Vec<u8>>> {
    conn.query_row(
        "SELECT value FROM vault_meta WHERE key = ?1",
        params![key],
        |row| row.get(0),
    )
    .optional()
    .map_err(Into::into)
}

fn put_meta(conn: &Connection, key: &str, value: &[u8]) -> anyhow::Result<()> {
    conn.execute(
        "INSERT INTO vault_meta (key, value) VALUES (?1, ?2)
         ON CONFLICT(key) DO UPDATE SET value = excluded.value",
        params![key, value],
    )?;
    Ok(())
}

fn generate_recovery_key() -> anyhow::Result<String> {
    const ALPHABET: &[u8; 32] = b"ABCDEFGHJKLMNPQRSTUVWXYZ23456789";
    let mut raw = [0u8; 24];
    getrandom::fill(&mut raw).map_err(|e| anyhow!("RNG error: {e}"))?;
    let chars: Vec<char> = raw
        .iter()
        .map(|b| ALPHABET[(*b as usize) % ALPHABET.len()] as char)
        .collect();
    let mut out = String::from("SDSSH");
    for chunk in chars.chunks(4) {
        out.push('-');
        for ch in chunk {
            out.push(*ch);
        }
    }
    Ok(out)
}

fn normalize_recovery_key(input: &str) -> String {
    let cleaned: String = input
        .trim()
        .to_uppercase()
        .chars()
        .filter(|c| c.is_ascii_alphanumeric())
        .collect();
    cleaned
        .strip_prefix("SDSSH")
        .unwrap_or(&cleaned)
        .to_string()
}

fn unwrap_dek_with_password(
    conn: &Connection,
    password: &str,
) -> anyhow::Result<Option<Zeroizing<[u8; 32]>>> {
    let salt = get_meta(conn, "salt")?.ok_or_else(|| anyhow!("Vault not initialized"))?;
    let nonce =
        get_meta(conn, "verifier_nonce")?.ok_or_else(|| anyhow!("Vault not initialized"))?;
    let verifier_ct =
        get_meta(conn, "verifier_ct")?.ok_or_else(|| anyhow!("Vault not initialized"))?;

    let pw_key = derive_key(password, &salt)?;
    match decrypt_bytes(&pw_key, &nonce, &verifier_ct) {
        Ok(pt) if pt == VERIFIER_PLAINTEXT => {}
        _ => return Ok(None),
    }

    if let (Some(wrapped_dek), Some(wrapped_nonce)) = (
        get_meta(conn, "pw_wrapped_dek")?,
        get_meta(conn, "pw_wrapped_dek_nonce")?,
    ) {
        let dek_bytes = decrypt_bytes(&pw_key, &wrapped_nonce, &wrapped_dek)?;
        if dek_bytes.len() != 32 {
            return Err(anyhow!("Invalid wrapped DEK length"));
        }
        let mut dek = Zeroizing::new([0u8; 32]);
        dek.copy_from_slice(&dek_bytes);
        Ok(Some(dek))
    } else {
        Ok(Some(pw_key))
    }
}

pub fn vault_status() -> anyhow::Result<VaultStatus> {
    let (conn, path) = open_db()?;
    let has_salt = get_meta(&conn, "salt")?.is_some();
    let has_recovery_key = get_meta(&conn, "recovery_wrapped_dek")?.is_some();
    let is_unlocked = master_key_slot()
        .lock()
        .map(|g| g.is_some())
        .unwrap_or(false);
    Ok(VaultStatus {
        is_initialized: has_salt,
        is_unlocked,
        has_recovery_key,
        db_path: path.to_string_lossy().to_string(),
    })
}

pub fn vault_setup(master_password: String) -> anyhow::Result<String> {
    if master_password.chars().count() < 6 {
        return Err(anyhow!("Master Password en az 6 karakter olmalıdır."));
    }
    let (mut conn, _) = open_db()?;
    if get_meta(&conn, "salt")?.is_some() {
        return Err(anyhow!("Vault is already initialized"));
    }

    let mut dek = Zeroizing::new([0u8; 32]);
    getrandom::fill(&mut *dek).map_err(|e| anyhow!("RNG error: {e}"))?;

    let mut salt = [0u8; 16];
    getrandom::fill(&mut salt).map_err(|e| anyhow!("RNG error: {e}"))?;
    let pw_key = derive_key(&master_password, &salt)?;
    let (v_nonce, verifier_ct) = encrypt_bytes(&pw_key, VERIFIER_PLAINTEXT)?;
    let (pw_dek_nonce, pw_wrapped_dek) = encrypt_bytes(&pw_key, &*dek)?;

    let recovery_key = generate_recovery_key()?;
    let mut rec_salt = [0u8; 16];
    getrandom::fill(&mut rec_salt).map_err(|e| anyhow!("RNG error: {e}"))?;
    let rk_key = derive_key(&normalize_recovery_key(&recovery_key), &rec_salt)?;
    let (rec_nonce, rec_wrapped_dek) = encrypt_bytes(&rk_key, &*dek)?;

    let tx = conn.transaction()?;
    put_meta(&tx, "salt", &salt)?;
    put_meta(&tx, "verifier_nonce", &v_nonce)?;
    put_meta(&tx, "verifier_ct", &verifier_ct)?;
    put_meta(&tx, "pw_wrapped_dek_nonce", &pw_dek_nonce)?;
    put_meta(&tx, "pw_wrapped_dek", &pw_wrapped_dek)?;
    put_meta(&tx, "recovery_salt", &rec_salt)?;
    put_meta(&tx, "recovery_nonce", &rec_nonce)?;
    put_meta(&tx, "recovery_wrapped_dek", &rec_wrapped_dek)?;
    tx.commit()?;

    if let Ok(mut guard) = master_key_slot().lock() {
        *guard = Some(dek);
    }
    Ok(recovery_key)
}

pub fn vault_unlock(master_password: String) -> anyhow::Result<bool> {
    let (conn, _) = open_db()?;
    match unwrap_dek_with_password(&conn, &master_password)? {
        Some(dek) => {
            if let Ok(mut guard) = master_key_slot().lock() {
                *guard = Some(dek);
            }
            Ok(true)
        }
        None => Ok(false),
    }
}

pub fn vault_lock() -> anyhow::Result<()> {
    if let Ok(mut guard) = master_key_slot().lock() {
        *guard = None;
    }
    Ok(())
}

pub fn vault_change_password(old_password: String, new_password: String) -> anyhow::Result<bool> {
    if new_password.chars().count() < 6 {
        return Err(anyhow!("Yeni Master Password en az 6 karakter olmalıdır."));
    }
    let (mut conn, _) = open_db()?;
    let Some(dek) = unwrap_dek_with_password(&conn, &old_password)? else {
        return Ok(false);
    };

    let mut new_salt = [0u8; 16];
    getrandom::fill(&mut new_salt).map_err(|e| anyhow!("RNG error: {e}"))?;
    let new_pw_key = derive_key(&new_password, &new_salt)?;
    let (new_v_nonce, new_v_ct) = encrypt_bytes(&new_pw_key, VERIFIER_PLAINTEXT)?;
    let (new_dek_nonce, new_wrapped_dek) = encrypt_bytes(&new_pw_key, &*dek)?;

    let tx = conn.transaction()?;
    put_meta(&tx, "salt", &new_salt)?;
    put_meta(&tx, "verifier_nonce", &new_v_nonce)?;
    put_meta(&tx, "verifier_ct", &new_v_ct)?;
    put_meta(&tx, "pw_wrapped_dek_nonce", &new_dek_nonce)?;
    put_meta(&tx, "pw_wrapped_dek", &new_wrapped_dek)?;
    tx.commit()?;

    if let Ok(mut guard) = master_key_slot().lock() {
        *guard = Some(dek);
    }
    Ok(true)
}

pub fn vault_generate_recovery_key() -> anyhow::Result<String> {
    let dek = current_key()?;
    let (mut conn, _) = open_db()?;
    let recovery_key = generate_recovery_key()?;
    let mut rec_salt = [0u8; 16];
    getrandom::fill(&mut rec_salt).map_err(|e| anyhow!("RNG error: {e}"))?;
    let rk_key = derive_key(&normalize_recovery_key(&recovery_key), &rec_salt)?;
    let (rec_nonce, rec_wrapped_dek) = encrypt_bytes(&rk_key, &*dek)?;

    let tx = conn.transaction()?;
    put_meta(&tx, "recovery_salt", &rec_salt)?;
    put_meta(&tx, "recovery_nonce", &rec_nonce)?;
    put_meta(&tx, "recovery_wrapped_dek", &rec_wrapped_dek)?;
    tx.commit()?;

    Ok(recovery_key)
}

pub fn vault_recover_with_key(
    recovery_key: String,
    new_master_password: String,
) -> anyhow::Result<bool> {
    if new_master_password.chars().count() < 6 {
        return Err(anyhow!("Yeni Master Password en az 6 karakter olmalıdır."));
    }
    let (mut conn, _) = open_db()?;
    let rec_salt = get_meta(&conn, "recovery_salt")?
        .ok_or_else(|| anyhow!("Kurtarma anahtarı tanımlı değil"))?;
    let rec_nonce = get_meta(&conn, "recovery_nonce")?
        .ok_or_else(|| anyhow!("Kurtarma anahtarı tanımlı değil"))?;
    let rec_wrapped_dek = get_meta(&conn, "recovery_wrapped_dek")?
        .ok_or_else(|| anyhow!("Kurtarma anahtarı tanımlı değil"))?;

    let rk_key = derive_key(&normalize_recovery_key(&recovery_key), &rec_salt)?;
    let Ok(dek_bytes) = decrypt_bytes(&rk_key, &rec_nonce, &rec_wrapped_dek) else {
        return Ok(false);
    };
    if dek_bytes.len() != 32 {
        return Ok(false);
    }
    let mut dek = Zeroizing::new([0u8; 32]);
    dek.copy_from_slice(&dek_bytes);

    let mut new_salt = [0u8; 16];
    getrandom::fill(&mut new_salt).map_err(|e| anyhow!("RNG error: {e}"))?;
    let new_pw_key = derive_key(&new_master_password, &new_salt)?;
    let (new_v_nonce, new_v_ct) = encrypt_bytes(&new_pw_key, VERIFIER_PLAINTEXT)?;
    let (new_dek_nonce, new_wrapped_dek) = encrypt_bytes(&new_pw_key, &*dek)?;

    let tx = conn.transaction()?;
    put_meta(&tx, "salt", &new_salt)?;
    put_meta(&tx, "verifier_nonce", &new_v_nonce)?;
    put_meta(&tx, "verifier_ct", &new_v_ct)?;
    put_meta(&tx, "pw_wrapped_dek_nonce", &new_dek_nonce)?;
    put_meta(&tx, "pw_wrapped_dek", &new_wrapped_dek)?;
    tx.commit()?;

    if let Ok(mut guard) = master_key_slot().lock() {
        *guard = Some(dek);
    }
    Ok(true)
}

pub fn vault_reset() -> anyhow::Result<()> {
    if let Ok(mut guard) = master_key_slot().lock() {
        *guard = None;
    }
    let path = vault_db_path()?;
    if path.exists() {
        std::fs::remove_file(&path)?;
    }
    Ok(())
}

pub fn vault_list_records(kind: String) -> anyhow::Result<Vec<VaultRecord>> {
    let key = current_key()?;
    let (conn, _) = open_db()?;
    let mut stmt = conn.prepare(
        "SELECT id, nonce, ciphertext FROM vault_records WHERE kind = ?1 ORDER BY updated_at ASC, id ASC",
    )?;
    let rows = stmt.query_map(params![kind], |row| {
        Ok((
            row.get::<_, String>(0)?,
            row.get::<_, Vec<u8>>(1)?,
            row.get::<_, Vec<u8>>(2)?,
        ))
    })?;

    let mut out = Vec::new();
    for row in rows {
        let (id, nonce, ct) = row?;
        let pt = decrypt_bytes(&key, &nonce, &ct)?;
        let json = String::from_utf8(pt).context("Invalid UTF-8 in vault record")?;
        out.push(VaultRecord { id, json });
    }
    Ok(out)
}

pub fn vault_upsert_record(kind: String, id: String, json: String) -> anyhow::Result<()> {
    let key = current_key()?;
    let (conn, _) = open_db()?;
    let (nonce, ct) = encrypt_bytes(&key, json.as_bytes())?;
    let now = SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .map(|d| d.as_secs() as i64)
        .unwrap_or(0);
    conn.execute(
        "INSERT INTO vault_records (kind, id, nonce, ciphertext, updated_at)
         VALUES (?1, ?2, ?3, ?4, ?5)
         ON CONFLICT(kind, id) DO UPDATE SET
           nonce = excluded.nonce,
           ciphertext = excluded.ciphertext,
           updated_at = excluded.updated_at",
        params![kind, id, nonce.as_slice(), ct, now],
    )?;
    Ok(())
}

pub fn vault_delete_record(kind: String, id: String) -> anyhow::Result<()> {
    let _ = current_key()?;
    let (conn, _) = open_db()?;
    conn.execute(
        "DELETE FROM vault_records WHERE kind = ?1 AND id = ?2",
        params![kind, id],
    )?;
    Ok(())
}
