use std::collections::HashMap;
use std::io::{Read, Write};
use std::path::PathBuf;
use std::sync::{Arc, Mutex, OnceLock};
use std::time::Duration;

use anyhow::{anyhow, Context};
use portable_pty::{native_pty_system, CommandBuilder, PtySize};
use russh::keys::{load_secret_key, PrivateKeyWithHashAlg, PublicKeyOrCertificate};
use russh::{client, ChannelMsg, Disconnect};
use russh_sftp::client::SftpSession;
use russh_sftp::protocol::OpenFlags;
use tokio::io::AsyncWriteExt;
use tokio::runtime::Runtime;
use tokio::sync::mpsc::{unbounded_channel, UnboundedReceiver, UnboundedSender};

use crate::frb_generated::StreamSink;

/// kind: 0 = Connected, 1 = Data, 2 = Error, 3 = Closed
#[derive(Clone)]
pub struct TerminalEvent {
    pub kind: u8,
    pub bytes: Vec<u8>,
    pub message: String,
}

/// kind: 0 = Password, 1 = PrivateKey, 2 = KeyboardInteractive
pub struct SshAuthConfig {
    pub kind: u8,
    pub password: String,
    pub key_path: String,
    pub passphrase: Option<String>,
}

pub struct SshConnectConfig {
    pub session_id: String,
    pub host: String,
    pub port: u16,
    pub username: String,
    pub auth: SshAuthConfig,
    pub term: String,
    pub cols: u32,
    pub rows: u32,
    pub keepalive_secs: u64,
    pub startup_command: Option<String>,
}

pub struct LocalShellConfig {
    pub session_id: String,
    pub program: String,
    pub args: Vec<String>,
    pub working_dir: String,
    pub env_vars: Vec<(String, String)>,
    pub term: String,
    pub cols: u32,
    pub rows: u32,
    pub startup_command: Option<String>,
}

enum TerminalCommand {
    Write(Vec<u8>),
    Resize { cols: u32, rows: u32 },
    Close,
}

static RUNTIME: OnceLock<Runtime> = OnceLock::new();
static SESSIONS: OnceLock<Mutex<HashMap<String, UnboundedSender<TerminalCommand>>>> =
    OnceLock::new();
static SFTP_SESSIONS: OnceLock<Mutex<HashMap<String, Arc<SftpSession>>>> = OnceLock::new();
static SSH_HANDLES: OnceLock<Mutex<HashMap<String, Arc<client::Handle<SshClientHandler>>>>> =
    OnceLock::new();

fn runtime() -> &'static Runtime {
    RUNTIME.get_or_init(|| {
        tokio::runtime::Builder::new_multi_thread()
            .enable_all()
            .build()
            .expect("failed to create tokio runtime")
    })
}

fn sessions() -> &'static Mutex<HashMap<String, UnboundedSender<TerminalCommand>>> {
    SESSIONS.get_or_init(|| Mutex::new(HashMap::new()))
}

fn register_session(session_id: &str, tx: UnboundedSender<TerminalCommand>) {
    if let Ok(mut guard) = sessions().lock() {
        if let Some(prev) = guard.insert(session_id.to_string(), tx) {
            let _ = prev.send(TerminalCommand::Close);
        }
    }
}

fn unregister_session(session_id: &str) {
    if let Ok(mut guard) = sessions().lock() {
        guard.remove(session_id);
    }
}

fn sftp_sessions() -> &'static Mutex<HashMap<String, Arc<SftpSession>>> {
    SFTP_SESSIONS.get_or_init(|| Mutex::new(HashMap::new()))
}

fn register_sftp(session_id: &str, sftp: Arc<SftpSession>) {
    if let Ok(mut guard) = sftp_sessions().lock() {
        guard.insert(session_id.to_string(), sftp);
    }
}

fn unregister_sftp(session_id: &str) {
    if let Ok(mut guard) = sftp_sessions().lock() {
        guard.remove(session_id);
    }
}

fn get_sftp(session_id: &str) -> anyhow::Result<Arc<SftpSession>> {
    let guard = sftp_sessions()
        .lock()
        .map_err(|_| anyhow!("SFTP session lock poisoned"))?;
    guard
        .get(session_id)
        .cloned()
        .ok_or_else(|| anyhow!("SFTP session not available for {session_id}"))
}

fn ssh_handles() -> &'static Mutex<HashMap<String, Arc<client::Handle<SshClientHandler>>>> {
    SSH_HANDLES.get_or_init(|| Mutex::new(HashMap::new()))
}

fn register_ssh_handle(session_id: &str, handle: Arc<client::Handle<SshClientHandler>>) {
    if let Ok(mut guard) = ssh_handles().lock() {
        guard.insert(session_id.to_string(), handle);
    }
}

fn unregister_ssh_handle(session_id: &str) {
    if let Ok(mut guard) = ssh_handles().lock() {
        guard.remove(session_id);
    }
}

fn get_ssh_handle(session_id: &str) -> anyhow::Result<Arc<client::Handle<SshClientHandler>>> {
    let guard = ssh_handles()
        .lock()
        .map_err(|_| anyhow!("SSH handle lock poisoned"))?;
    guard
        .get(session_id)
        .cloned()
        .ok_or_else(|| anyhow!("SSH handle not available for {session_id}"))
}

fn expand_tilde(path: &str) -> PathBuf {
    let trimmed = path.trim();
    if trimmed == "~" || trimmed.starts_with("~/") {
        if let Ok(home) = std::env::var("HOME") {
            if trimmed == "~" {
                return PathBuf::from(home);
            }
            return PathBuf::from(home).join(&trimmed[2..]);
        }
    }
    PathBuf::from(trimmed)
}

struct SshClientHandler;

impl client::Handler for SshClientHandler {
    type Error = russh::Error;

    async fn check_server_key(
        &mut self,
        _server_public_key: &PublicKeyOrCertificate,
    ) -> Result<bool, Self::Error> {
        Ok(true)
    }
}

pub fn start_ssh_session(
    config: SshConnectConfig,
    sink: StreamSink<TerminalEvent>,
) -> anyhow::Result<()> {
    let (tx, rx) = unbounded_channel::<TerminalCommand>();
    let session_id = config.session_id.clone();
    register_session(&session_id, tx);

    runtime().spawn(async move {
        if let Err(err) = run_ssh_session(config, rx, &sink).await {
            let _ = sink.add(TerminalEvent {
                kind: 2,
                bytes: Vec::new(),
                message: err.to_string(),
            });
            let _ = sink.add(TerminalEvent {
                kind: 3,
                bytes: Vec::new(),
                message: err.to_string(),
            });
        }
        unregister_session(&session_id);
        unregister_sftp(&session_id);
        unregister_ssh_handle(&session_id);
    });

    Ok(())
}

async fn authenticate_keyboard_interactive(
    session: &mut client::Handle<SshClientHandler>,
    username: &str,
    password: &str,
) -> anyhow::Result<bool> {
    let mut resp = session
        .authenticate_keyboard_interactive_start(username, None)
        .await?;
    loop {
        match resp {
            client::KeyboardInteractiveAuthResponse::Success => return Ok(true),
            client::KeyboardInteractiveAuthResponse::Failure { .. } => return Ok(false),
            client::KeyboardInteractiveAuthResponse::InfoRequest { prompts, .. } => {
                let answers = prompts.iter().map(|_| password.to_string()).collect();
                resp = session
                    .authenticate_keyboard_interactive_respond(answers)
                    .await?;
            }
        }
    }
}

async fn run_ssh_session(
    config: SshConnectConfig,
    mut rx: UnboundedReceiver<TerminalCommand>,
    sink: &StreamSink<TerminalEvent>,
) -> anyhow::Result<()> {
    let keepalive = if config.keepalive_secs > 0 {
        Some(Duration::from_secs(config.keepalive_secs))
    } else {
        None
    };

    let client_config = Arc::new(client::Config {
        inactivity_timeout: None,
        keepalive_interval: keepalive,
        keepalive_max: 3,
        ..Default::default()
    });

    let addr = (config.host.as_str(), config.port);
    let mut session = tokio::time::timeout(
        Duration::from_secs(15),
        client::connect(client_config, addr, SshClientHandler),
    )
    .await
    .context("SSH connection timed out")??;

    let authenticated = match config.auth.kind {
        0 => {
            let res = session
                .authenticate_password(&config.username, &config.auth.password)
                .await?;
            if res.success() {
                true
            } else {
                authenticate_keyboard_interactive(
                    &mut session,
                    &config.username,
                    &config.auth.password,
                )
                .await
                .unwrap_or(false)
            }
        }
        1 => {
            let expanded = expand_tilde(&config.auth.key_path);
            let key_pair = load_secret_key(&expanded, config.auth.passphrase.as_deref())
                .with_context(|| format!("Failed to load private key: {}", expanded.display()))?;
            let hash_alg = session.best_supported_rsa_hash().await?.flatten();
            let res = session
                .authenticate_publickey(
                    &config.username,
                    PrivateKeyWithHashAlg::new(Arc::new(key_pair), hash_alg),
                )
                .await?;
            res.success()
        }
        _ => {
            authenticate_keyboard_interactive(&mut session, &config.username, &config.auth.password)
                .await?
        }
    };

    if !authenticated {
        return Err(anyhow!("SSH authentication failed for {}", config.username));
    }

    let session = Arc::new(session);
    register_ssh_handle(&config.session_id, Arc::clone(&session));

    if let Ok(sftp_ch) = session.channel_open_session().await {
        if sftp_ch.request_subsystem(true, "sftp").await.is_ok() {
            if let Ok(sftp) = SftpSession::new(sftp_ch.into_stream()).await {
                register_sftp(&config.session_id, Arc::new(sftp));
            }
        }
    }

    let mut channel = session.channel_open_session().await?;
    let cols = config.cols.max(20);
    let rows = config.rows.max(5);
    let term = if config.term.trim().is_empty() {
        "xterm-256color"
    } else {
        config.term.as_str()
    };

    channel
        .request_pty(false, term, cols, rows, 0, 0, &[])
        .await?;
    channel.request_shell(false).await?;

    let _ = sink.add(TerminalEvent {
        kind: 0,
        bytes: Vec::new(),
        message: String::new(),
    });

    if let Some(cmd) = config.startup_command {
        let trimmed = cmd.trim();
        if !trimmed.is_empty() {
            let mut line = trimmed.as_bytes().to_vec();
            line.push(b'\n');
            channel.data(&line[..]).await?;
        }
    }

    let close_reason;

    loop {
        tokio::select! {
            cmd = rx.recv() => {
                match cmd {
                    Some(TerminalCommand::Write(bytes)) => {
                        if !bytes.is_empty() {
                            channel.data(&bytes[..]).await?;
                        }
                    }
                    Some(TerminalCommand::Resize { cols, rows }) => {
                        let _ = channel.window_change(cols.max(10), rows.max(2), 0, 0).await;
                    }
                    Some(TerminalCommand::Close) | None => {
                        let _ = channel.eof().await;
                        close_reason = "Closed by user".to_string();
                        break;
                    }
                }
            }
            msg = channel.wait() => {
                match msg {
                    Some(ChannelMsg::Data { ref data }) => {
                        let _ = sink.add(TerminalEvent {
                            kind: 1,
                            bytes: data.to_vec(),
                            message: String::new(),
                        });
                    }
                    Some(ChannelMsg::ExtendedData { ref data, .. }) => {
                        let _ = sink.add(TerminalEvent {
                            kind: 1,
                            bytes: data.to_vec(),
                            message: String::new(),
                        });
                    }
                    Some(ChannelMsg::Eof) | Some(ChannelMsg::Close) | None => {
                        close_reason = "Remote closed connection".to_string();
                        break;
                    }
                    _ => {}
                }
            }
        }
    }

    let _ = session
        .disconnect(Disconnect::ByApplication, "", "en")
        .await;
    let _ = sink.add(TerminalEvent {
        kind: 3,
        bytes: Vec::new(),
        message: close_reason,
    });
    Ok(())
}

pub fn start_local_shell(
    config: LocalShellConfig,
    sink: StreamSink<TerminalEvent>,
) -> anyhow::Result<()> {
    if let Err(err) = run_local_shell(config, sink.clone()) {
        let _ = sink.add(TerminalEvent {
            kind: 2,
            bytes: Vec::new(),
            message: err.to_string(),
        });
        let _ = sink.add(TerminalEvent {
            kind: 3,
            bytes: Vec::new(),
            message: err.to_string(),
        });
    }
    Ok(())
}

fn run_local_shell(
    config: LocalShellConfig,
    sink: StreamSink<TerminalEvent>,
) -> anyhow::Result<()> {
    let pty_system = native_pty_system();
    let pair = pty_system.openpty(PtySize {
        rows: config.rows.max(5) as u16,
        cols: config.cols.max(20) as u16,
        pixel_width: 0,
        pixel_height: 0,
    })?;

    let program = if config.program.trim().is_empty() {
        std::env::var("SHELL").unwrap_or_else(|_| "/bin/zsh".to_string())
    } else {
        config.program.clone()
    };

    let mut cmd = CommandBuilder::new(&program);
    if config.args.is_empty() && (program.ends_with("zsh") || program.ends_with("bash")) {
        cmd.arg("-l");
    } else {
        for arg in &config.args {
            if !arg.is_empty() {
                cmd.arg(arg);
            }
        }
    }

    let cwd = expand_tilde(&config.working_dir);
    if cwd.exists() {
        cmd.cwd(cwd);
    }

    let term = if config.term.trim().is_empty() {
        "xterm-256color"
    } else {
        config.term.as_str()
    };
    cmd.env("TERM", term);
    cmd.env("COLORTERM", "truecolor");
    if std::env::var_os("LANG").is_none() {
        cmd.env("LANG", "en_US.UTF-8");
    }
    for (k, v) in &config.env_vars {
        if !k.trim().is_empty() {
            cmd.env(k.trim(), v);
        }
    }

    let mut child = pair.slave.spawn_command(cmd)?;
    drop(pair.slave);

    let mut reader = pair.master.try_clone_reader()?;
    let mut writer = pair.master.take_writer()?;

    let (tx, mut rx) = unbounded_channel::<TerminalCommand>();
    let session_id = config.session_id.clone();
    register_session(&session_id, tx);

    let _ = sink.add(TerminalEvent {
        kind: 0,
        bytes: Vec::new(),
        message: String::new(),
    });

    if let Some(startup) = config.startup_command {
        let trimmed = startup.trim();
        if !trimmed.is_empty() {
            let _ = writer.write_all(trimmed.as_bytes());
            let _ = writer.write_all(b"\n");
            let _ = writer.flush();
        }
    }

    let reader_session_id = session_id.clone();
    std::thread::spawn(move || {
        let mut buf = [0u8; 8192];
        loop {
            match reader.read(&mut buf) {
                Ok(0) => break,
                Ok(n) => {
                    let _ = sink.add(TerminalEvent {
                        kind: 1,
                        bytes: buf[..n].to_vec(),
                        message: String::new(),
                    });
                }
                Err(_) => break,
            }
        }
        unregister_session(&reader_session_id);
        let _ = sink.add(TerminalEvent {
            kind: 3,
            bytes: Vec::new(),
            message: "Shell exited".to_string(),
        });
    });

    std::thread::spawn(move || {
        let master = pair.master;
        while let Some(command) = rx.blocking_recv() {
            match command {
                TerminalCommand::Write(bytes) => {
                    if writer.write_all(&bytes).is_err() {
                        break;
                    }
                    let _ = writer.flush();
                }
                TerminalCommand::Resize { cols, rows } => {
                    let _ = master.resize(PtySize {
                        rows: rows.max(2) as u16,
                        cols: cols.max(10) as u16,
                        pixel_width: 0,
                        pixel_height: 0,
                    });
                }
                TerminalCommand::Close => {
                    let _ = child.kill();
                    break;
                }
            }
        }
        let _ = child.wait();
    });

    Ok(())
}

#[flutter_rust_bridge::frb(sync)]
pub fn terminal_write(session_id: String, data: Vec<u8>) -> anyhow::Result<()> {
    if let Ok(guard) = sessions().lock() {
        if let Some(tx) = guard.get(&session_id) {
            let _ = tx.send(TerminalCommand::Write(data));
        }
    }
    Ok(())
}

#[flutter_rust_bridge::frb(sync)]
pub fn terminal_resize(session_id: String, cols: u32, rows: u32) -> anyhow::Result<()> {
    if let Ok(guard) = sessions().lock() {
        if let Some(tx) = guard.get(&session_id) {
            let _ = tx.send(TerminalCommand::Resize { cols, rows });
        }
    }
    Ok(())
}

#[flutter_rust_bridge::frb(sync)]
pub fn terminal_close(session_id: String) -> anyhow::Result<()> {
    if let Ok(mut guard) = sessions().lock() {
        if let Some(tx) = guard.remove(&session_id) {
            let _ = tx.send(TerminalCommand::Close);
        }
    }
    unregister_sftp(&session_id);
    unregister_ssh_handle(&session_id);
    Ok(())
}

pub struct RemoteFileEntry {
    pub name: String,
    pub full_path: String,
    pub is_directory: bool,
    pub size_bytes: u64,
    pub modified_epoch_secs: i64,
    pub permissions: String,
}

pub struct RemoteDirListing {
    pub resolved_path: String,
    pub entries: Vec<RemoteFileEntry>,
}

fn format_unix_mode(mode: u32) -> String {
    let flags = [
        (0o400, 'r'),
        (0o200, 'w'),
        (0o100, 'x'),
        (0o040, 'r'),
        (0o020, 'w'),
        (0o010, 'x'),
        (0o004, 'r'),
        (0o002, 'w'),
        (0o001, 'x'),
    ];
    flags
        .iter()
        .map(|(bit, ch)| if mode & bit != 0 { *ch } else { '-' })
        .collect()
}

pub async fn sftp_list_dir(session_id: String, path: String) -> anyhow::Result<RemoteDirListing> {
    runtime()
        .spawn(async move {
            let sftp = get_sftp(&session_id)?;
            let target = if path.trim().is_empty() || path.trim() == "~" {
                "."
            } else {
                path.trim()
            };
            let resolved_path = sftp
                .canonicalize(target)
                .await
                .unwrap_or_else(|_| target.to_string());
            let read_dir = sftp.read_dir(&resolved_path).await?;
            let base = resolved_path.trim_end_matches('/');

            let mut entries = Vec::new();
            for item in read_dir {
                let name = item.file_name();
                if name == "." || name == ".." {
                    continue;
                }
                let full_path = if base.is_empty() {
                    format!("/{name}")
                } else {
                    format!("{base}/{name}")
                };
                let meta = item.metadata();
                let is_directory = if meta.is_symlink() {
                    sftp.metadata(&full_path)
                        .await
                        .map(|m| m.is_dir())
                        .unwrap_or(false)
                } else {
                    meta.is_dir()
                };
                let size_bytes = meta.size.unwrap_or(0);
                let modified_epoch_secs = meta.mtime.map(|m| m as i64).unwrap_or(0);
                let permissions = meta
                    .permissions
                    .map(format_unix_mode)
                    .unwrap_or_else(|| "---------".to_string());

                entries.push(RemoteFileEntry {
                    name,
                    full_path,
                    is_directory,
                    size_bytes,
                    modified_epoch_secs,
                    permissions,
                });
            }

            entries.sort_by(|a, b| {
                b.is_directory
                    .cmp(&a.is_directory)
                    .then_with(|| a.name.to_lowercase().cmp(&b.name.to_lowercase()))
            });

            Ok(RemoteDirListing {
                resolved_path,
                entries,
            })
        })
        .await
        .map_err(|e| anyhow!("SFTP task join error: {e}"))?
}

pub async fn sftp_download_file(
    session_id: String,
    remote_path: String,
    local_path: String,
) -> anyhow::Result<u64> {
    runtime()
        .spawn(async move {
            let sftp = get_sftp(&session_id)?;
            let mut remote_file = sftp.open(&remote_path).await?;
            let mut local_file = tokio::fs::File::create(&local_path).await?;
            let copied = tokio::io::copy(&mut remote_file, &mut local_file).await?;
            local_file.flush().await?;
            Ok(copied)
        })
        .await
        .map_err(|e| anyhow!("SFTP download join error: {e}"))?
}

pub async fn sftp_upload_file(
    session_id: String,
    local_path: String,
    remote_path: String,
) -> anyhow::Result<u64> {
    runtime()
        .spawn(async move {
            let sftp = get_sftp(&session_id)?;
            let mut local_file = tokio::fs::File::open(&local_path).await?;
            let mut remote_file = sftp
                .open_with_flags(
                    &remote_path,
                    OpenFlags::CREATE | OpenFlags::TRUNCATE | OpenFlags::WRITE,
                )
                .await?;
            let copied = tokio::io::copy(&mut local_file, &mut remote_file).await?;
            remote_file.flush().await?;
            Ok(copied)
        })
        .await
        .map_err(|e| anyhow!("SFTP upload join error: {e}"))?
}

pub async fn sftp_upload_dir(
    session_id: String,
    local_dir: String,
    remote_dir: String,
) -> anyhow::Result<u64> {
    runtime()
        .spawn(async move {
            let sftp = get_sftp(&session_id)?;
            let _ = sftp.create_dir(&remote_dir).await;
            let mut total_bytes: u64 = 0;
            let mut stack = vec![(PathBuf::from(&local_dir), remote_dir)];

            while let Some((cur_local, cur_remote)) = stack.pop() {
                let mut entries = tokio::fs::read_dir(&cur_local).await?;
                while let Some(entry) = entries.next_entry().await? {
                    let file_name = entry.file_name().to_string_lossy().to_string();
                    let child_local = entry.path();
                    let base = cur_remote.trim_end_matches('/');
                    let child_remote = if base.is_empty() {
                        format!("/{file_name}")
                    } else {
                        format!("{base}/{file_name}")
                    };
                    let meta = entry.metadata().await?;
                    if meta.is_dir() {
                        let _ = sftp.create_dir(&child_remote).await;
                        stack.push((child_local, child_remote));
                    } else if meta.is_file() {
                        let mut lf = tokio::fs::File::open(&child_local).await?;
                        let mut rf = sftp
                            .open_with_flags(
                                &child_remote,
                                OpenFlags::CREATE | OpenFlags::TRUNCATE | OpenFlags::WRITE,
                            )
                            .await?;
                        total_bytes += tokio::io::copy(&mut lf, &mut rf).await?;
                        rf.flush().await?;
                    }
                }
            }

            Ok(total_bytes)
        })
        .await
        .map_err(|e| anyhow!("SFTP upload dir join error: {e}"))?
}

pub async fn sftp_download_dir(
    session_id: String,
    remote_dir: String,
    local_dir: String,
) -> anyhow::Result<u64> {
    runtime()
        .spawn(async move {
            let sftp = get_sftp(&session_id)?;
            tokio::fs::create_dir_all(&local_dir).await?;
            let mut total_bytes: u64 = 0;
            let mut stack = vec![(remote_dir, PathBuf::from(&local_dir))];

            while let Some((cur_remote, cur_local)) = stack.pop() {
                let read_dir = sftp.read_dir(&cur_remote).await?;
                let base = cur_remote.trim_end_matches('/');
                for item in read_dir {
                    let name = item.file_name();
                    if name == "." || name == ".." {
                        continue;
                    }
                    let child_remote = if base.is_empty() {
                        format!("/{name}")
                    } else {
                        format!("{base}/{name}")
                    };
                    let child_local = cur_local.join(&name);
                    let meta = item.metadata();
                    let is_dir = if meta.is_symlink() {
                        sftp.metadata(&child_remote)
                            .await
                            .map(|m| m.is_dir())
                            .unwrap_or(false)
                    } else {
                        meta.is_dir()
                    };

                    if is_dir {
                        tokio::fs::create_dir_all(&child_local).await?;
                        stack.push((child_remote, child_local));
                    } else {
                        let mut rf = sftp.open(&child_remote).await?;
                        let mut lf = tokio::fs::File::create(&child_local).await?;
                        total_bytes += tokio::io::copy(&mut rf, &mut lf).await?;
                        lf.flush().await?;
                    }
                }
            }

            Ok(total_bytes)
        })
        .await
        .map_err(|e| anyhow!("SFTP download dir join error: {e}"))?
}

pub struct RemotePrincipal {
    pub id: u32,
    pub name: String,
}

pub struct RemoteFileProperties {
    pub path: String,
    pub name: String,
    pub is_directory: bool,
    pub size_bytes: u64,
    pub modified_epoch_secs: i64,
    pub accessed_epoch_secs: i64,
    pub mode: u32,
    pub uid: u32,
    pub gid: u32,
    pub users: Vec<RemotePrincipal>,
    pub groups: Vec<RemotePrincipal>,
}

fn parse_etc_entries(bytes: &[u8]) -> Vec<RemotePrincipal> {
    let text = String::from_utf8_lossy(bytes);
    let mut seen = std::collections::HashSet::new();
    let mut list = Vec::new();
    for line in text.lines() {
        let trimmed = line.trim();
        if trimmed.is_empty() || trimmed.starts_with('#') {
            continue;
        }
        let mut parts = trimmed.split(':');
        let Some(name) = parts.next() else { continue };
        let _pw = parts.next();
        let Some(id_str) = parts.next() else { continue };
        if let Ok(id) = id_str.trim().parse::<u32>() {
            if seen.insert(id) {
                list.push(RemotePrincipal {
                    id,
                    name: name.trim().to_string(),
                });
            }
        }
    }
    list.sort_by(|a, b| a.name.to_lowercase().cmp(&b.name.to_lowercase()));
    list
}

pub async fn sftp_create_dir(session_id: String, path: String) -> anyhow::Result<()> {
    runtime()
        .spawn(async move {
            let sftp = get_sftp(&session_id)?;
            sftp.create_dir(&path).await?;
            Ok(())
        })
        .await
        .map_err(|e| anyhow!("SFTP create_dir join error: {e}"))?
}

pub async fn sftp_rename(
    session_id: String,
    old_path: String,
    new_path: String,
) -> anyhow::Result<()> {
    runtime()
        .spawn(async move {
            let sftp = get_sftp(&session_id)?;
            sftp.rename(&old_path, &new_path).await?;
            Ok(())
        })
        .await
        .map_err(|e| anyhow!("SFTP rename join error: {e}"))?
}

pub async fn sftp_remove(
    session_id: String,
    path: String,
    is_directory: bool,
) -> anyhow::Result<()> {
    runtime()
        .spawn(async move {
            let sftp = get_sftp(&session_id)?;
            if !is_directory {
                sftp.remove_file(&path).await?;
                return Ok(());
            }

            let mut stack: Vec<(String, bool)> = vec![(path, false)];
            while let Some((cur, visited)) = stack.pop() {
                if visited {
                    sftp.remove_dir(&cur).await?;
                    continue;
                }
                stack.push((cur.clone(), true));
                let read_dir = sftp.read_dir(&cur).await?;
                let base = cur.trim_end_matches('/');
                for item in read_dir {
                    let name = item.file_name();
                    if name == "." || name == ".." {
                        continue;
                    }
                    let child = if base.is_empty() {
                        format!("/{name}")
                    } else {
                        format!("{base}/{name}")
                    };
                    let meta = item.metadata();
                    if meta.is_dir() && !meta.is_symlink() {
                        stack.push((child, false));
                    } else {
                        sftp.remove_file(&child).await?;
                    }
                }
            }
            Ok(())
        })
        .await
        .map_err(|e| anyhow!("SFTP remove join error: {e}"))?
}

pub async fn sftp_get_properties(
    session_id: String,
    path: String,
) -> anyhow::Result<RemoteFileProperties> {
    runtime()
        .spawn(async move {
            let sftp = get_sftp(&session_id)?;
            let meta = sftp.metadata(&path).await?;
            let users = match sftp.read("/etc/passwd").await {
                Ok(bytes) => parse_etc_entries(&bytes),
                Err(_) => Vec::new(),
            };
            let groups = match sftp.read("/etc/group").await {
                Ok(bytes) => parse_etc_entries(&bytes),
                Err(_) => Vec::new(),
            };
            let name = path
                .trim_end_matches('/')
                .rsplit('/')
                .next()
                .unwrap_or(&path)
                .to_string();

            Ok(RemoteFileProperties {
                path,
                name,
                is_directory: meta.is_dir(),
                size_bytes: meta.size.unwrap_or(0),
                modified_epoch_secs: meta.mtime.map(|m| m as i64).unwrap_or(0),
                accessed_epoch_secs: meta.atime.map(|a| a as i64).unwrap_or(0),
                mode: meta.permissions.unwrap_or(0) & 0o7777,
                uid: meta.uid.unwrap_or(0),
                gid: meta.gid.unwrap_or(0),
                users,
                groups,
            })
        })
        .await
        .map_err(|e| anyhow!("SFTP get_properties join error: {e}"))?
}

pub async fn sftp_set_properties(
    session_id: String,
    path: String,
    mode: u32,
    uid: Option<u32>,
    gid: Option<u32>,
    recursive: bool,
) -> anyhow::Result<()> {
    runtime()
        .spawn(async move {
            let sftp = get_sftp(&session_id)?;
            let attrs = russh_sftp::protocol::FileAttributes {
                permissions: Some(mode & 0o7777),
                uid,
                gid,
                ..Default::default()
            };
            sftp.set_metadata(&path, attrs.clone()).await?;

            if recursive {
                let mut stack = vec![path];
                while let Some(cur) = stack.pop() {
                    let Ok(read_dir) = sftp.read_dir(&cur).await else {
                        continue;
                    };
                    let base = cur.trim_end_matches('/');
                    for item in read_dir {
                        let name = item.file_name();
                        if name == "." || name == ".." {
                            continue;
                        }
                        let child = if base.is_empty() {
                            format!("/{name}")
                        } else {
                            format!("{base}/{name}")
                        };
                        sftp.set_metadata(&child, attrs.clone()).await?;
                        let meta = item.metadata();
                        if meta.is_dir() && !meta.is_symlink() {
                            stack.push(child);
                        }
                    }
                }
            }
            Ok(())
        })
        .await
        .map_err(|e| anyhow!("SFTP set_properties join error: {e}"))?
}


pub struct CoreCpuTimes {
    pub core_id: String,
    pub total: u64,
    pub idle: u64,
}

pub struct ProcessMetric {
    pub pid: u32,
    pub user: String,
    pub cpu_percent: f64,
    pub mem_percent: f64,
    pub command: String,
}

pub struct DiskMetric {
    pub mount: String,
    pub total_kb: u64,
    pub used_kb: u64,
}

pub struct RemoteSystemMetrics {
    pub hostname: String,
    pub uptime_secs: u64,
    pub load_1: f64,
    pub load_5: f64,
    pub load_15: f64,
    pub tasks_running: u32,
    pub tasks_total: u32,
    pub cpu_total: u64,
    pub cpu_idle: u64,
    pub cores: Vec<CoreCpuTimes>,
    pub mem_total_kb: u64,
    pub mem_used_kb: u64,
    pub mem_cached_kb: u64,
    pub swap_total_kb: u64,
    pub swap_used_kb: u64,
    pub net_rx_bytes: u64,
    pub net_tx_bytes: u64,
    pub disks: Vec<DiskMetric>,
    pub top_processes: Vec<ProcessMetric>,
}

const METRICS_CMD: &str = "sh -c 'echo ===HOST===; hostname 2>/dev/null; echo ===STAT===; cat /proc/stat 2>/dev/null; echo ===MEM===; cat /proc/meminfo 2>/dev/null; echo ===LOAD===; cat /proc/loadavg 2>/dev/null; echo ===UPTIME===; cat /proc/uptime 2>/dev/null; echo ===NET===; cat /proc/net/dev 2>/dev/null; echo ===DISK===; df -kP 2>/dev/null; echo ===PS===; ps -eo pid=,user=,pcpu=,pmem=,comm= --sort=-pcpu 2>/dev/null | head -n 15'";

pub async fn ssh_fetch_system_metrics(session_id: String) -> anyhow::Result<RemoteSystemMetrics> {
    runtime()
        .spawn(async move {
            let handle = get_ssh_handle(&session_id)?;
            let output = tokio::time::timeout(Duration::from_secs(5), async {
                let mut channel = handle.channel_open_session().await?;
                channel.exec(true, METRICS_CMD).await?;
                let mut stdout = Vec::new();
                while let Some(msg) = channel.wait().await {
                    match msg {
                        ChannelMsg::Data { ref data } => stdout.extend_from_slice(data),
                        ChannelMsg::Eof | ChannelMsg::Close => break,
                        _ => {}
                    }
                }
                Ok::<String, anyhow::Error>(String::from_utf8_lossy(&stdout).into_owned())
            })
            .await
            .context("Timed out fetching remote system metrics")??;

            Ok(parse_remote_metrics(&output))
        })
        .await
        .map_err(|e| anyhow!("Metrics task join error: {e}"))?
}

fn parse_remote_metrics(raw: &str) -> RemoteSystemMetrics {
    let mut section = "";
    let mut hostname = String::new();
    let mut cpu_total: u64 = 0;
    let mut cpu_idle: u64 = 0;
    let mut cores: Vec<CoreCpuTimes> = Vec::new();

    let mut mem_total_kb: u64 = 0;
    let mut mem_free_kb: u64 = 0;
    let mut mem_available_kb: Option<u64> = None;
    let mut buffers_kb: u64 = 0;
    let mut cached_kb: u64 = 0;
    let mut swap_total_kb: u64 = 0;
    let mut swap_free_kb: u64 = 0;

    let mut load_1: f64 = 0.0;
    let mut load_5: f64 = 0.0;
    let mut load_15: f64 = 0.0;
    let mut tasks_running: u32 = 0;
    let mut tasks_total: u32 = 0;
    let mut uptime_secs: u64 = 0;

    let mut net_rx_bytes: u64 = 0;
    let mut net_tx_bytes: u64 = 0;
    let mut disks: Vec<DiskMetric> = Vec::new();
    let mut seen_mounts = std::collections::HashSet::new();
    let mut top_processes: Vec<ProcessMetric> = Vec::new();

    for line in raw.lines() {
        let trimmed = line.trim();
        if trimmed.starts_with("===") && trimmed.ends_with("===") {
            section = trimmed;
            continue;
        }
        if trimmed.is_empty() {
            continue;
        }

        match section {
            "===HOST===" => {
                if hostname.is_empty() {
                    hostname = trimmed.to_string();
                }
            }
            "===STAT===" => {
                let mut parts = trimmed.split_whitespace();
                let Some(label) = parts.next() else { continue };
                if label == "cpu" || (label.starts_with("cpu") && label[3..].chars().all(|c| c.is_ascii_digit())) {
                    let nums: Vec<u64> = parts.filter_map(|p| p.parse::<u64>().ok()).collect();
                    if nums.len() >= 4 {
                        let total: u64 = nums.iter().sum();
                        let idle = nums[3] + nums.get(4).copied().unwrap_or(0);
                        if label == "cpu" {
                            cpu_total = total;
                            cpu_idle = idle;
                        } else {
                            cores.push(CoreCpuTimes {
                                core_id: label.to_string(),
                                total,
                                idle,
                            });
                        }
                    }
                }
            }
            "===MEM===" => {
                if let Some((k, rest)) = trimmed.split_once(':') {
                    let val = rest
                        .split_whitespace()
                        .next()
                        .and_then(|v| v.parse::<u64>().ok())
                        .unwrap_or(0);
                    match k.trim() {
                        "MemTotal" => mem_total_kb = val,
                        "MemFree" => mem_free_kb = val,
                        "MemAvailable" => mem_available_kb = Some(val),
                        "Buffers" => buffers_kb = val,
                        "Cached" => cached_kb = val,
                        "SwapTotal" => swap_total_kb = val,
                        "SwapFree" => swap_free_kb = val,
                        _ => {}
                    }
                }
            }
            "===LOAD===" => {
                let parts: Vec<&str> = trimmed.split_whitespace().collect();
                if parts.len() >= 4 {
                    load_1 = parts[0].parse().unwrap_or(0.0);
                    load_5 = parts[1].parse().unwrap_or(0.0);
                    load_15 = parts[2].parse().unwrap_or(0.0);
                    if let Some((r, t)) = parts[3].split_once('/') {
                        tasks_running = r.parse().unwrap_or(0);
                        tasks_total = t.parse().unwrap_or(0);
                    }
                }
            }
            "===UPTIME===" => {
                if let Some(first) = trimmed.split_whitespace().next() {
                    uptime_secs = first.parse::<f64>().unwrap_or(0.0) as u64;
                }
            }
            "===NET===" => {
                if let Some((iface, rest)) = trimmed.split_once(':') {
                    let iface_name = iface.trim();
                    if iface_name == "lo" {
                        continue;
                    }
                    let cols: Vec<u64> = rest
                        .split_whitespace()
                        .filter_map(|v| v.parse::<u64>().ok())
                        .collect();
                    if cols.len() >= 9 {
                        net_rx_bytes = net_rx_bytes.saturating_add(cols[0]);
                        net_tx_bytes = net_tx_bytes.saturating_add(cols[8]);
                    }
                }
            }
            "===DISK===" => {
                if trimmed.starts_with("Filesystem") {
                    continue;
                }
                let cols: Vec<&str> = trimmed.split_whitespace().collect();
                if cols.len() >= 6 {
                    let fs = cols[0];
                    let mount = cols[5..].join(" ");
                    let skip_fs = matches!(
                        fs,
                        "tmpfs" | "devtmpfs" | "squashfs" | "overlay" | "udev" | "efivarfs"
                    );
                    let skip_mount = mount.starts_with("/snap")
                        || mount.starts_with("/run")
                        || mount.starts_with("/dev")
                        || mount.starts_with("/sys")
                        || mount.starts_with("/proc")
                        || mount == "/boot/efi";
                    if skip_fs || skip_mount || !seen_mounts.insert(mount.clone()) {
                        continue;
                    }
                    let total_kb = cols[1].parse::<u64>().unwrap_or(0);
                    let used_kb = cols[2].parse::<u64>().unwrap_or(0);
                    if total_kb > 0 {
                        disks.push(DiskMetric {
                            mount,
                            total_kb,
                            used_kb,
                        });
                    }
                }
            }
            "===PS===" => {
                let cols: Vec<&str> = trimmed.split_whitespace().collect();
                if cols.len() >= 5 {
                    let Ok(pid) = cols[0].parse::<u32>() else { continue };
                    let user = cols[1].to_string();
                    let cpu_percent = cols[2].parse::<f64>().unwrap_or(0.0);
                    let mem_percent = cols[3].parse::<f64>().unwrap_or(0.0);
                    let command = cols[4..].join(" ");
                    top_processes.push(ProcessMetric {
                        pid,
                        user,
                        cpu_percent,
                        mem_percent,
                        command,
                    });
                }
            }
            _ => {}
        }
    }

    let mem_cached_kb = buffers_kb.saturating_add(cached_kb);
    let avail_kb = mem_available_kb.unwrap_or_else(|| mem_free_kb.saturating_add(mem_cached_kb));
    let mem_used_kb = mem_total_kb.saturating_sub(avail_kb);
    let swap_used_kb = swap_total_kb.saturating_sub(swap_free_kb);

    disks.sort_by(|a, b| {
        let a_root = a.mount == "/";
        let b_root = b.mount == "/";
        b_root.cmp(&a_root).then_with(|| a.mount.cmp(&b.mount))
    });
    disks.truncate(4);
    top_processes.truncate(15);

    RemoteSystemMetrics {
        hostname,
        uptime_secs,
        load_1,
        load_5,
        load_15,
        tasks_running,
        tasks_total,
        cpu_total,
        cpu_idle,
        cores,
        mem_total_kb,
        mem_used_kb,
        mem_cached_kb,
        swap_total_kb,
        swap_used_kb,
        net_rx_bytes,
        net_tx_bytes,
        disks,
        top_processes,
    }
}
