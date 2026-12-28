import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sd_ssh_terminal/l10n/app_l10n.dart';
import 'package:sd_ssh_terminal/models/app_settings.dart';
import 'package:sd_ssh_terminal/services/remote_edit_service.dart';
import 'package:sd_ssh_terminal/theme/app_theme.dart';

class SettingsDialog extends StatefulWidget {
  final AppSettings initialSettings;
  final String vaultDbPath;
  final ValueChanged<AppSettings> onChanged;
  final VoidCallback onChangeMasterPassword;
  final VoidCallback onGenerateRecoveryKey;

  const SettingsDialog({
    super.key,
    required this.initialSettings,
    required this.vaultDbPath,
    required this.onChanged,
    required this.onChangeMasterPassword,
    required this.onGenerateRecoveryKey,
  });

  @override
  State<SettingsDialog> createState() => _SettingsDialogState();
}

class _SettingsDialogState extends State<SettingsDialog> {
  late AppSettings _settings;
  late final TextEditingController _shellCtrl;
  String _selectedNode = 'Appearance';
  bool _terminalExpanded = true;
  bool _copiedPath = false;
  late final List<EditorOption> _detectedEditors;

  @override
  void initState() {
    super.initState();
    _settings = widget.initialSettings;
    _shellCtrl = TextEditingController(text: _settings.localShell);
    _detectedEditors = RemoteEditService.detectEditors();
  }

  @override
  void dispose() {
    _shellCtrl.dispose();
    super.dispose();
  }

  void _update(AppSettings next) {
    AppColors.applyTheme(next.theme);
    AppL10n.setLanguage(next.language);
    setState(() => _settings = next);
    widget.onChanged(next);
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.transparent,
      child: Container(
        width: 720,
        height: 500,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          color: AppColors.bgPanel,
          border: Border.all(color: AppColors.borderMedium),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.55),
              blurRadius: 28,
              offset: const Offset(0, 14),
            ),
          ],
        ),
        child: Column(
          children: [
            Expanded(
              child: Row(
                children: [
                  _buildSidebar(),
                  Container(width: 1, color: AppColors.borderSubtle),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: SingleChildScrollView(
                        child: _buildContent(),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Container(height: 1, color: AppColors.borderSubtle),
            _buildFooter(),
          ],
        ),
      ),
    );
  }

  Widget _buildSidebar() {
    return Container(
      width: 205,
      decoration: BoxDecoration(
        color: AppColors.bgSidebar.withValues(alpha: 0.8),
        borderRadius: const BorderRadius.only(topLeft: Radius.circular(12)),
      ),
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: ListView(
        children: [
          _treeItem('Application', l10n('Application', 'Uygulama')),
          _treeItem('Appearance', l10n('Appearance', 'Görünüm')),
          _treeItem('Security', l10n('Security', 'Güvenlik')),
          _treeGroup(
            label: l10n('Terminal', 'Terminal'),
            expanded: _terminalExpanded,
            onToggle: () =>
                setState(() => _terminalExpanded = !_terminalExpanded),
          ),
          if (_terminalExpanded) ...[
            _treeItem('Font', l10n('Font', 'Yazı Tipi'), indent: true),
            _treeItem('Caret', l10n('Caret', 'İmleç'), indent: true),
          ],
          _treeItem('Filer', l10n('Filer', 'Dosya Yöneticisi')),
        ],
      ),
    );
  }

  Widget _treeItem(String key, String label, {bool indent = false}) {
    final selected = _selectedNode == key;
    return InkWell(
      onTap: () => setState(() => _selectedNode = key),
      child: Container(
        height: 30,
        padding: EdgeInsets.only(left: indent ? 34 : 18, right: 12),
        color: selected
            ? Colors.white.withValues(alpha: 0.10)
            : Colors.transparent,
        alignment: Alignment.centerLeft,
        child: Text(
          label,
          style: TextStyle(
            fontSize: 13,
            fontWeight: selected ? FontWeight.w500 : FontWeight.w400,
            color: selected ? Colors.white : AppColors.textSecondary,
          ),
        ),
      ),
    );
  }

  Widget _treeGroup({
    required String label,
    required bool expanded,
    required VoidCallback onToggle,
  }) {
    return InkWell(
      onTap: onToggle,
      child: Container(
        height: 30,
        padding: const EdgeInsets.only(left: 10, right: 12),
        alignment: Alignment.centerLeft,
        child: Row(
          children: [
            Icon(
              expanded
                  ? Icons.keyboard_arrow_down_rounded
                  : Icons.keyboard_arrow_right_rounded,
              size: 16,
              color: AppColors.textMuted,
            ),
            const SizedBox(width: 4),
            Text(
              label,
              style: TextStyle(
                fontSize: 13,
                color: AppColors.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildContent() {
    switch (_selectedNode) {
      case 'Application':
        final editorOptions = [
          'System Default',
          ..._detectedEditors.map((e) => e.label),
        ];
        final editorValue = editorOptions.contains(_settings.defaultEditor)
            ? _settings.defaultEditor
            : 'System Default';
        return _sectionBox(
          title: l10n('Application', 'Uygulama'),
          children: [
            _row(
              label: l10n('Language / Dil:', 'Dil / Language:'),
              child: _dropdown(
                value: _settings.language == 'tr' ? 'Türkçe' : 'English',
                items: const ['English', 'Türkçe'],
                onChanged: (v) => _update(
                  _settings.copyWith(language: v == 'Türkçe' ? 'tr' : 'en'),
                ),
              ),
            ),
            const SizedBox(height: 12),
            _row(
              label: l10n('Default Editor:', 'Varsayılan Editör:'),
              child: _dropdown(
                value: editorValue,
                items: editorOptions,
                onChanged: (v) => _update(_settings.copyWith(defaultEditor: v)),
              ),
            ),
            const SizedBox(height: 12),
            _row(
              label: l10n('* Local Shell:', '* Yerel Kabuk:'),
              child: SizedBox(
                height: 30,
                child: TextField(
                  controller: _shellCtrl,
                  onChanged: (v) =>
                      _update(_settings.copyWith(localShell: v.trim())),
                  style: TextStyle(fontSize: 12.5, color: AppColors.textPrimary),
                  decoration: InputDecoration(
                    hintText: '/bin/zsh (empty = system \$SHELL)',
                    hintStyle: TextStyle(fontSize: 12, color: AppColors.textMuted),
                    filled: true,
                    fillColor: Colors.white.withValues(alpha: 0.06),
                    contentPadding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(6),
                      borderSide: BorderSide(color: AppColors.borderSubtle),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(6),
                      borderSide: BorderSide(color: AppColors.borderSubtle),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(6),
                      borderSide: BorderSide(color: AppColors.accentPurple),
                    ),
                  ),
                ),
              ),
            ),
          ],
        );

      case 'Appearance':
        final themes = AppColors.themeNames;
        return _sectionBox(
          title: l10n('Appearance', 'Görünüm'),
          children: [
            _row(
              label: l10n('Theme:', 'Tema:'),
              child: _dropdown(
                value: themes.contains(_settings.theme)
                    ? _settings.theme
                    : themes.first,
                items: themes,
                onChanged: (v) => _update(_settings.copyWith(theme: v)),
              ),
            ),
            const SizedBox(height: 12),
            _row(
              label: 'Window opacity:',
              child: _stepper(
                display: _settings.windowOpacity.toStringAsFixed(2),
                onDecrement: () => _update(
                  _settings.copyWith(
                    windowOpacity:
                        (_settings.windowOpacity - 0.05).clamp(0.75, 1.0),
                  ),
                ),
                onIncrement: () => _update(
                  _settings.copyWith(
                    windowOpacity:
                        (_settings.windowOpacity + 0.05).clamp(0.75, 1.0),
                  ),
                ),
              ),
            ),
          ],
        );

      case 'Security':
        const lockLabels = <int, String>{
          0: 'Never',
          5: '5 minutes',
          15: '15 minutes',
          30: '30 minutes',
          60: '60 minutes',
        };
        final currentLockLabel =
            lockLabels[_settings.autoLockMinutes] ?? 'Never';
        return _sectionBox(
          title: 'Security & Vault',
          children: [
            _row(
              label: 'Auto-lock:',
              child: _dropdown(
                value: currentLockLabel,
                items: lockLabels.values.toList(),
                onChanged: (v) {
                  final entry = lockLabels.entries.firstWhere(
                    (e) => e.value == v,
                    orElse: () => const MapEntry(0, 'Never'),
                  );
                  _update(_settings.copyWith(autoLockMinutes: entry.key));
                },
              ),
            ),
            const SizedBox(height: 14),
            _row(
              label: 'Master Password:',
              child: Align(
                alignment: Alignment.centerLeft,
                child: OutlinedButton.icon(
                  onPressed: widget.onChangeMasterPassword,
                  icon: const Icon(Icons.key_rounded, size: 15),
                  label: const Text('Master Password Değiştir...'),
                ),
              ),
            ),
            const SizedBox(height: 10),
            _row(
              label: 'Recovery Key:',
              child: Align(
                alignment: Alignment.centerLeft,
                child: OutlinedButton.icon(
                  onPressed: widget.onGenerateRecoveryKey,
                  icon: const Icon(Icons.verified_user_outlined, size: 15),
                  label: const Text('Kurtarma Anahtarı Oluştur...'),
                ),
              ),
            ),
            const SizedBox(height: 12),
            _row(
              label: 'Vault DB:',
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      widget.vaultDbPath,
                      style: TextStyle(
                        fontSize: 11,
                        fontFamily: 'Menlo',
                        color: AppColors.textMuted,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  IconButton(
                    iconSize: 15,
                    tooltip: 'Kopyala',
                    icon: Icon(
                      _copiedPath ? Icons.check_rounded : Icons.copy_rounded,
                      color: _copiedPath
                          ? AppColors.statusGreen
                          : AppColors.textSecondary,
                    ),
                    onPressed: () async {
                      await Clipboard.setData(
                        ClipboardData(text: widget.vaultDbPath),
                      );
                      if (!mounted) return;
                      setState(() => _copiedPath = true);
                    },
                  ),
                ],
              ),
            ),
          ],
        );

      case 'Font':
        const fonts = [
          'Menlo',
          'Monaco',
          'SF Mono',
          'Courier',
          'Fira Code',
          'JetBrains Mono',
        ];
        const bufferOptions = ['2000', '5000', '10000', '25000', '50000'];
        final bufStr = _settings.terminalBufferLines.toString();
        return _sectionBox(
          title: 'Terminal Font',
          children: [
            _row(
              label: 'Font family:',
              child: _dropdown(
                value: fonts.contains(_settings.terminalFontFamily)
                    ? _settings.terminalFontFamily
                    : fonts.first,
                items: fonts,
                onChanged: (v) =>
                    _update(_settings.copyWith(terminalFontFamily: v)),
              ),
            ),
            const SizedBox(height: 12),
            _row(
              label: 'Font size:',
              child: _stepper(
                display: '${_settings.terminalFontSize.toStringAsFixed(0)} px',
                onDecrement: () => _update(
                  _settings.copyWith(
                    terminalFontSize:
                        (_settings.terminalFontSize - 1).clamp(10.0, 22.0),
                  ),
                ),
                onIncrement: () => _update(
                  _settings.copyWith(
                    terminalFontSize:
                        (_settings.terminalFontSize + 1).clamp(10.0, 22.0),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            _row(
              label: '* Buffer lines:',
              child: _dropdown(
                value: bufferOptions.contains(bufStr) ? bufStr : '10000',
                items: bufferOptions,
                onChanged: (v) => _update(
                  _settings.copyWith(
                    terminalBufferLines: int.tryParse(v) ?? 10000,
                  ),
                ),
              ),
            ),
          ],
        );

      case 'Caret':
        const cursors = ['Block', 'Underline', 'Vertical Bar'];
        return _sectionBox(
          title: 'Terminal Caret',
          children: [
            _row(
              label: 'Cursor style:',
              child: _dropdown(
                value: cursors.contains(_settings.terminalCursorType)
                    ? _settings.terminalCursorType
                    : 'Block',
                items: cursors,
                onChanged: (v) =>
                    _update(_settings.copyWith(terminalCursorType: v)),
              ),
            ),
          ],
        );

      case 'Filer':
        return _sectionBox(
          title: 'Filer (Local & Server)',
          children: [
            _row(
              label: 'Hidden files:',
              child: Align(
                alignment: Alignment.centerLeft,
                child: Switch(
                  value: _settings.showHiddenFiles,
                  activeThumbColor: AppColors.accentPurple,
                  onChanged: (v) =>
                      _update(_settings.copyWith(showHiddenFiles: v)),
                ),
              ),
            ),
            const SizedBox(height: 8),
            _row(
              label: 'Confirm delete:',
              child: Align(
                alignment: Alignment.centerLeft,
                child: Switch(
                  value: _settings.confirmBeforeDelete,
                  activeThumbColor: AppColors.accentPurple,
                  onChanged: (v) =>
                      _update(_settings.copyWith(confirmBeforeDelete: v)),
                ),
              ),
            ),
          ],
        );

      default:
        return const SizedBox.shrink();
    }
  }

  Widget _sectionBox({
    required String title,
    required List<Widget> children,
  }) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.borderSubtle),
        color: Colors.white.withValues(alpha: 0.02),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            title,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 16),
          ...children,
        ],
      ),
    );
  }

  Widget _row({required String label, required Widget child}) {
    return Row(
      children: [
        SizedBox(
          width: 135,
          child: Text(
            label,
            textAlign: TextAlign.right,
            style: TextStyle(fontSize: 12.5, color: AppColors.textSecondary),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(child: child),
      ],
    );
  }

  Widget _dropdown({
    required String value,
    required List<String> items,
    required ValueChanged<String> onChanged,
  }) {
    return Container(
      height: 30,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(6),
        color: Colors.white.withValues(alpha: 0.06),
        border: Border.all(color: AppColors.borderSubtle),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: value,
          isExpanded: true,
          dropdownColor: AppColors.bgHeader,
          style: TextStyle(fontSize: 12.5, color: AppColors.textPrimary),
          items: items
              .map((e) => DropdownMenuItem<String>(value: e, child: Text(e)))
              .toList(),
          onChanged: (v) {
            if (v != null) onChanged(v);
          },
        ),
      ),
    );
  }

  Widget _stepper({
    required String display,
    required VoidCallback onDecrement,
    required VoidCallback onIncrement,
  }) {
    return Container(
      height: 30,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(6),
        color: Colors.white.withValues(alpha: 0.06),
        border: Border.all(color: AppColors.borderSubtle),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              display,
              style: TextStyle(fontSize: 12.5, color: AppColors.textPrimary),
            ),
          ),
          InkWell(
            onTap: onDecrement,
            child: Icon(
              Icons.remove_rounded,
              size: 16,
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(width: 8),
          InkWell(
            onTap: onIncrement,
            child: Icon(
              Icons.add_rounded,
              size: 16,
              color: AppColors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFooter() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
      child: Row(
        children: [
          Text(
            l10n(
              '* Requires a restart / new session to take effect',
              '* Değişikliklerin geçerli olması için yeni oturum / yeniden başlatma gerekir',
            ),
            style: TextStyle(
              fontSize: 11.5,
              color: AppColors.statusAmber,
            ),
          ),
          const Spacer(),
          OutlinedButton(
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.textPrimary,
              side: BorderSide(color: AppColors.accentPurple),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(7),
              ),
            ),
            onPressed: () => Navigator.of(context).pop(),
            child: Text(l10n('Close', 'Kapat')),
          ),
        ],
      ),
    );
  }
}
