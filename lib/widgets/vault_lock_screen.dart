import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sd_ssh_terminal/src/rust/api/vault.dart';
import 'package:sd_ssh_terminal/theme/app_theme.dart';

class VaultLockScreen extends StatefulWidget {
  final bool isInitialized;
  final bool hasRecoveryKey;
  final String dbPath;
  final VoidCallback onUnlocked;
  final VoidCallback onVaultReset;
  final VoidCallback onStartWindowDrag;

  const VaultLockScreen({
    super.key,
    required this.isInitialized,
    required this.hasRecoveryKey,
    required this.dbPath,
    required this.onUnlocked,
    required this.onVaultReset,
    required this.onStartWindowDrag,
  });

  @override
  State<VaultLockScreen> createState() => _VaultLockScreenState();
}

class _VaultLockScreenState extends State<VaultLockScreen> {
  final _passwordCtrl = TextEditingController();
  final _confirmCtrl = TextEditingController();
  final _recoveryCtrl = TextEditingController();
  bool _obscure = true;
  bool _busy = false;
  bool _recoveryMode = false;
  String? _error;

  @override
  void dispose() {
    _passwordCtrl.dispose();
    _confirmCtrl.dispose();
    _recoveryCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    if (_recoveryMode) {
      final rk = _recoveryCtrl.text.trim();
      final newPass = _passwordCtrl.text;
      if (rk.isEmpty) {
        setState(() => _error = 'Kurtarma anahtarını girin.');
        return;
      }
      if (newPass.length < 6) {
        setState(
          () => _error = 'Yeni Master Password en az 6 karakter olmalıdır.',
        );
        return;
      }
      if (newPass != _confirmCtrl.text) {
        setState(() => _error = 'Yeni parolalar eşleşmiyor.');
        return;
      }
      setState(() {
        _busy = true;
        _error = null;
      });
      try {
        final ok = await vaultRecoverWithKey(
          recoveryKey: rk,
          newMasterPassword: newPass,
        );
        if (!mounted) return;
        if (ok) {
          widget.onUnlocked();
        } else {
          setState(() {
            _busy = false;
            _error = 'Geçersiz kurtarma anahtarı.';
          });
        }
      } catch (e) {
        if (!mounted) return;
        setState(() {
          _busy = false;
          _error = e.toString();
        });
      }
      return;
    }

    final pass = _passwordCtrl.text;
    if (pass.length < 6) {
      setState(() => _error = 'Master Password en az 6 karakter olmalıdır.');
      return;
    }
    if (!widget.isInitialized && pass != _confirmCtrl.text) {
      setState(() => _error = 'Parolalar eşleşmiyor.');
      return;
    }

    setState(() {
      _busy = true;
      _error = null;
    });

    try {
      if (widget.isInitialized) {
        final ok = await vaultUnlock(masterPassword: pass);
        if (!mounted) return;
        if (ok) {
          widget.onUnlocked();
        } else {
          setState(() {
            _busy = false;
            _error = 'Hatalı Master Password.';
          });
        }
      } else {
        final recoveryKey = await vaultSetup(masterPassword: pass);
        if (!mounted) return;
        await showDialog<void>(
          context: context,
          barrierDismissible: false,
          builder: (_) => RecoveryKeyDialog(
            recoveryKey: recoveryKey,
            isInitialSetup: true,
          ),
        );
        if (!mounted) return;
        widget.onUnlocked();
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = e.toString();
      });
    }
  }

  Future<void> _confirmReset() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.bgPanel,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: BorderSide(color: AppColors.borderMedium),
        ),
        title: Text(
          'Kasayı Sıfırla',
          style: TextStyle(fontSize: 14, color: AppColors.textPrimary),
        ),
        content: Text(
          'Bu işlem mevcut şifreli kasayı (tüm kayıtlı sunucular ve OneKey profilleri) kalıcı olarak silecektir. Devam etmek istiyor musunuz?',
          style: TextStyle(fontSize: 12.5, color: AppColors.textSecondary),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(
              'İptal',
              style: TextStyle(color: AppColors.textSecondary),
            ),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.redAccent,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Sıfırla'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await vaultReset();
    if (!mounted) return;
    widget.onVaultReset();
  }

  @override
  Widget build(BuildContext context) {
    final isSetup = !widget.isInitialized;
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppColors.borderMedium, width: 1),
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Color(0xFF1D1533),
                Color(0xFF151024),
                Color(0xFF141020),
              ],
            ),
          ),
          child: Column(
            children: [
              GestureDetector(
                behavior: HitTestBehavior.translucent,
                onPanStart: (_) => widget.onStartWindowDrag(),
                child: const SizedBox(height: 44, width: double.infinity),
              ),
              Expanded(
                child: Center(
                  child: Container(
                    width: 400,
                    padding: const EdgeInsets.all(24),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(14),
                      color: AppColors.bgPanel.withValues(alpha: 0.92),
                      border: Border.all(color: AppColors.borderMedium),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.45),
                          blurRadius: 28,
                          offset: const Offset(0, 14),
                        ),
                      ],
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Container(
                              width: 38,
                              height: 38,
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(10),
                                color: AppColors.accentPurple
                                    .withValues(alpha: 0.2),
                                border: Border.all(
                                  color: AppColors.accentPurple
                                      .withValues(alpha: 0.5),
                                ),
                              ),
                              child: Icon(
                                isSetup
                                    ? Icons.shield_outlined
                                    : Icons.lock_outline_rounded,
                                color: AppColors.accentPink,
                                size: 20,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    isSetup
                                        ? 'Kasa Oluştur (Master Password)'
                                        : 'Kasayı Aç',
                                    style: TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w600,
                                      color: AppColors.textPrimary,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    isSetup
                                        ? 'Sunucu ve OneKey bilgileriniz Argon2id + AES-256-GCM ile şifrelenir.'
                                        : 'Kayıtlı sunucu ve anahtarlarınıza erişmek için Master Password girin.',
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      color: AppColors.textSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 18),
                        if (_recoveryMode) ...[
                          TextField(
                            controller: _recoveryCtrl,
                            autofocus: true,
                            style: TextStyle(
                              fontSize: 12.5,
                              fontFamily: 'Menlo',
                              color: AppColors.textPrimary,
                            ),
                            decoration: InputDecoration(
                              hintText: 'SDSSH-XXXX-XXXX-XXXX-...',
                              hintStyle: TextStyle(
                                fontSize: 12,
                                color: AppColors.textMuted,
                              ),
                              filled: true,
                              fillColor: Colors.white.withValues(alpha: 0.06),
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 10,
                              ),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(8),
                                borderSide:
                                    BorderSide(color: AppColors.borderSubtle),
                              ),
                              enabledBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(8),
                                borderSide:
                                    BorderSide(color: AppColors.borderSubtle),
                              ),
                              focusedBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(8),
                                borderSide:
                                    BorderSide(color: AppColors.accentPurple),
                              ),
                            ),
                          ),
                          const SizedBox(height: 10),
                        ],
                        _buildField(
                          controller: _passwordCtrl,
                          hint: _recoveryMode
                              ? 'Yeni Master Password'
                              : 'Master Password',
                          autofocus: !_recoveryMode,
                          onSubmitted: (_) => _submit(),
                        ),
                        if (isSetup || _recoveryMode) ...[
                          const SizedBox(height: 10),
                          _buildField(
                            controller: _confirmCtrl,
                            hint: _recoveryMode
                                ? 'Yeni Master Password (Tekrar)'
                                : 'Master Password (Tekrar)',
                            autofocus: false,
                            onSubmitted: (_) => _submit(),
                          ),
                        ],
                        if (_error != null) ...[
                          const SizedBox(height: 10),
                          Text(
                            _error!,
                            style: const TextStyle(
                              fontSize: 12,
                              color: Colors.redAccent,
                            ),
                          ),
                        ],
                        const SizedBox(height: 16),
                        SizedBox(
                          height: 36,
                          child: ElevatedButton(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppColors.accentPurple,
                              foregroundColor: Colors.white,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(8),
                              ),
                            ),
                            onPressed: _busy ? null : _submit,
                            child: _busy
                                ? const SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : Text(
                                    _recoveryMode
                                        ? 'Kurtar ve Yeni Şifre Belirle'
                                        : isSetup
                                            ? 'Kasayı Oluştur'
                                            : 'Kilidi Aç',
                                    style: const TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                          ),
                        ),
                        if (!isSetup) ...[
                          const SizedBox(height: 10),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              if (widget.hasRecoveryKey)
                                TextButton(
                                  onPressed: _busy
                                      ? null
                                      : () => setState(() {
                                            _recoveryMode = !_recoveryMode;
                                            _error = null;
                                          }),
                                  child: Text(
                                    _recoveryMode
                                        ? 'Master Password ile Aç'
                                        : 'Kurtarma Anahtarı ile Aç',
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      color: AppColors.accentPink,
                                    ),
                                  ),
                                )
                              else
                                const SizedBox.shrink(),
                              TextButton(
                                onPressed: _busy ? null : _confirmReset,
                                child: Text(
                                  'Kasayı Sıfırla',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    color: AppColors.textMuted,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                        const SizedBox(height: 12),
                        Text(
                          widget.dbPath,
                          style: TextStyle(
                            fontSize: 10,
                            color: AppColors.textMuted,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildField({
    required TextEditingController controller,
    required String hint,
    required bool autofocus,
    required ValueChanged<String> onSubmitted,
  }) {
    return TextField(
      controller: controller,
      obscureText: _obscure,
      autofocus: autofocus,
      onSubmitted: onSubmitted,
      style: TextStyle(fontSize: 13, color: AppColors.textPrimary),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: TextStyle(fontSize: 12.5, color: AppColors.textMuted),
        filled: true,
        fillColor: Colors.white.withValues(alpha: 0.06),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        suffixIcon: IconButton(
          icon: Icon(
            _obscure
                ? Icons.visibility_outlined
                : Icons.visibility_off_outlined,
            size: 16,
            color: AppColors.textSecondary,
          ),
          onPressed: () => setState(() => _obscure = !_obscure),
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: BorderSide(color: AppColors.borderSubtle),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: BorderSide(color: AppColors.borderSubtle),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: BorderSide(color: AppColors.accentPurple),
        ),
      ),
    );
  }
}

class ChangeMasterPasswordDialog extends StatefulWidget {
  const ChangeMasterPasswordDialog({super.key});

  @override
  State<ChangeMasterPasswordDialog> createState() =>
      _ChangeMasterPasswordDialogState();
}

class _ChangeMasterPasswordDialogState
    extends State<ChangeMasterPasswordDialog> {
  final _oldCtrl = TextEditingController();
  final _newCtrl = TextEditingController();
  final _confirmCtrl = TextEditingController();
  bool _obscure = true;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _oldCtrl.dispose();
    _newCtrl.dispose();
    _confirmCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    final oldPass = _oldCtrl.text;
    final newPass = _newCtrl.text;
    if (oldPass.isEmpty) {
      setState(() => _error = 'Mevcut Master Password girin.');
      return;
    }
    if (newPass.length < 6) {
      setState(() => _error = 'Yeni Master Password en az 6 karakter olmalıdır.');
      return;
    }
    if (newPass != _confirmCtrl.text) {
      setState(() => _error = 'Yeni parolalar eşleşmiyor.');
      return;
    }

    setState(() {
      _busy = true;
      _error = null;
    });

    try {
      final ok = await vaultChangePassword(
        oldPassword: oldPass,
        newPassword: newPass,
      );
      if (!mounted) return;
      if (ok) {
        Navigator.of(context).pop(true);
      } else {
        setState(() {
          _busy = false;
          _error = 'Mevcut Master Password hatalı.';
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = e.toString();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.transparent,
      child: Container(
        width: 400,
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          color: AppColors.bgPanel,
          border: Border.all(color: AppColors.borderMedium),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.45),
              blurRadius: 24,
              offset: const Offset(0, 12),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Master Password Değiştir',
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Tüm kayıtlı sunucu ve OneKey verileri yeni anahtarla yeniden şifrelenir.',
              style: TextStyle(fontSize: 11.5, color: AppColors.textSecondary),
            ),
            const SizedBox(height: 14),
            _field(_oldCtrl, 'Mevcut Master Password', autofocus: true),
            const SizedBox(height: 10),
            _field(_newCtrl, 'Yeni Master Password'),
            const SizedBox(height: 10),
            _field(_confirmCtrl, 'Yeni Master Password (Tekrar)'),
            if (_error != null) ...[
              const SizedBox(height: 10),
              Text(
                _error!,
                style: const TextStyle(fontSize: 12, color: Colors.redAccent),
              ),
            ],
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: _busy ? null : () => Navigator.of(context).pop(),
                  child: Text(
                    'İptal',
                    style: TextStyle(color: AppColors.textSecondary),
                  ),
                ),
                const SizedBox(width: 8),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.accentPurple,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(7),
                    ),
                  ),
                  onPressed: _busy ? null : _submit,
                  child: _busy
                      ? const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Text('Güncelle'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _field(
    TextEditingController controller,
    String hint, {
    bool autofocus = false,
  }) {
    return TextField(
      controller: controller,
      obscureText: _obscure,
      autofocus: autofocus,
      onSubmitted: (_) => _submit(),
      style: TextStyle(fontSize: 13, color: AppColors.textPrimary),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: TextStyle(fontSize: 12.5, color: AppColors.textMuted),
        filled: true,
        fillColor: Colors.white.withValues(alpha: 0.06),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        suffixIcon: IconButton(
          icon: Icon(
            _obscure
                ? Icons.visibility_outlined
                : Icons.visibility_off_outlined,
            size: 16,
            color: AppColors.textSecondary,
          ),
          onPressed: () => setState(() => _obscure = !_obscure),
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: BorderSide(color: AppColors.borderSubtle),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: BorderSide(color: AppColors.borderSubtle),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: BorderSide(color: AppColors.accentPurple),
        ),
      ),
    );
  }
}


class RecoveryKeyDialog extends StatefulWidget {
  final String recoveryKey;
  final bool isInitialSetup;

  const RecoveryKeyDialog({
    super.key,
    required this.recoveryKey,
    this.isInitialSetup = false,
  });

  @override
  State<RecoveryKeyDialog> createState() => _RecoveryKeyDialogState();
}

class _RecoveryKeyDialogState extends State<RecoveryKeyDialog> {
  bool _copied = false;

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.transparent,
      child: Container(
        width: 460,
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          color: AppColors.bgPanel,
          border: Border.all(color: AppColors.borderMedium),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.45),
              blurRadius: 24,
              offset: const Offset(0, 12),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(
                  Icons.verified_user_outlined,
                  color: AppColors.accentPink,
                  size: 20,
                ),
                const SizedBox(width: 10),
                Text(
                  'Kurtarma Anahtarı (Recovery Key)',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textPrimary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              'Master Password\'ünüzü unutursanız bu anahtar ile tüm sunucu ve OneKey verilerinizi kurtarabilirsiniz. Güvenli bir yere kaydedin.',
              style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(8),
                color: Colors.white.withValues(alpha: 0.06),
                border: Border.all(color: AppColors.borderSubtle),
              ),
              child: SelectableText(
                widget.recoveryKey,
                style: TextStyle(
                  fontSize: 13.5,
                  fontFamily: 'Menlo',
                  fontWeight: FontWeight.w600,
                  color: AppColors.textPrimary,
                ),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton.icon(
                  onPressed: () async {
                    await Clipboard.setData(
                      ClipboardData(text: widget.recoveryKey),
                    );
                    if (!mounted) return;
                    setState(() => _copied = true);
                  },
                  icon: Icon(
                    _copied ? Icons.check_rounded : Icons.copy_rounded,
                    size: 15,
                    color: _copied
                        ? AppColors.statusGreen
                        : AppColors.textSecondary,
                  ),
                  label: Text(
                    _copied ? 'Kopyalandı' : 'Kopyala',
                    style: TextStyle(
                      color: _copied
                          ? AppColors.statusGreen
                          : AppColors.textSecondary,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.accentPurple,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(7),
                    ),
                  ),
                  onPressed: () => Navigator.of(context).pop(),
                  child: Text(
                    widget.isInitialSetup ? 'Kaydettim, Devam Et' : 'Kapat',
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
