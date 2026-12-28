import 'package:material_ui/material_ui.dart';
import 'package:sd_ssh_terminal/l10n/app_l10n.dart';
import 'package:sd_ssh_terminal/models/ssh_models.dart';
import 'package:sd_ssh_terminal/services/private_key_picker_service.dart';
import 'package:sd_ssh_terminal/theme/app_theme.dart';

const double kSessionFieldHeight = 32.0;

class SessionSectionHeader extends StatelessWidget {
  final String title;
  final String? subtitle;

  const SessionSectionHeader({
    super.key,
    required this.title,
    this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: AppColors.textPrimary,
            ),
          ),
          if (subtitle != null) ...[
            const SizedBox(height: 3),
            Text(
              subtitle!,
              style: TextStyle(
                fontSize: 11,
                color: AppColors.textMuted,
              ),
            ),
          ],
          const SizedBox(height: 8),
          Container(height: 1, color: AppColors.borderSubtle),
        ],
      ),
    );
  }
}

class SessionFormRow extends StatelessWidget {
  final String label;
  final Widget child;
  final Color? labelColor;
  final bool alignTop;
  final double labelWidth;

  const SessionFormRow({
    super.key,
    required this.label,
    required this.child,
    this.labelColor,
    this.alignTop = false,
    this.labelWidth = 136,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment:
          alignTop ? CrossAxisAlignment.start : CrossAxisAlignment.center,
      children: [
        SizedBox(
          width: labelWidth,
          child: Padding(
            padding: EdgeInsets.only(top: alignTop ? 7 : 0, right: 12),
            child: Text(
              label,
              textAlign: TextAlign.right,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12,
                height: 1.2,
                fontFamily: 'Menlo',
                color: labelColor ?? AppColors.textSecondary,
              ),
            ),
          ),
        ),
        Expanded(child: child),
      ],
    );
  }
}

class SessionCompactInput extends StatefulWidget {
  final TextEditingController? controller;
  final String? initialValue;
  final String hint;
  final bool obscureText;
  final bool enabled;
  final ValueChanged<String>? onChanged;

  const SessionCompactInput({
    super.key,
    this.controller,
    this.initialValue,
    required this.hint,
    this.obscureText = false,
    this.enabled = true,
    this.onChanged,
  });

  @override
  State<SessionCompactInput> createState() => _SessionCompactInputState();
}

class _SessionCompactInputState extends State<SessionCompactInput> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    return Focus(
      onFocusChange: (f) => setState(() => _focused = f),
      child: Container(
        height: kSessionFieldHeight,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: const Color(0xFF151221),
          borderRadius: BorderRadius.circular(5),
          border: Border.all(
            color: _focused
                ? AppColors.accentPurple.withValues(alpha: 0.7)
                : AppColors.borderSubtle,
          ),
        ),
        child: TextFormField(
          controller: widget.controller,
          initialValue: widget.controller == null ? widget.initialValue : null,
          obscureText: widget.obscureText,
          enabled: widget.enabled,
          onChanged: widget.onChanged,
          textAlignVertical: TextAlignVertical.center,
          style: TextStyle(
            fontSize: 12,
            height: 1.25,
            fontFamily: 'Menlo',
            color:
                widget.enabled ? AppColors.textPrimary : AppColors.textMuted,
          ),
          decoration: InputDecoration(
            isDense: true,
            isCollapsed: true,
            border: InputBorder.none,
            hintText: widget.hint,
            hintStyle: TextStyle(
              fontSize: 12,
              height: 1.25,
              color: AppColors.textMuted,
            ),
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          ),
        ),
      ),
    );
  }
}

class SessionPrivateKeyField extends StatelessWidget {
  final TextEditingController controller;
  final ValueChanged<String>? onChanged;

  const SessionPrivateKeyField({
    super.key,
    required this.controller,
    this.onChanged,
  });

  Future<void> _browse(BuildContext context) async {
    final path = await PrivateKeyPickerService.pickPrivateKeyPath();
    if (path == null) return;
    controller.text = path;
    onChanged?.call(path);
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: SessionCompactInput(
            controller: controller,
            hint: '~/.ssh/id_ed25519',
            onChanged: onChanged,
          ),
        ),
        const SizedBox(width: 6),
        Tooltip(
          message: l10n('Select from file', 'Dosyadan seç'),
          child: InkWell(
            onTap: () => _browse(context),
            borderRadius: BorderRadius.circular(6),
            child: Container(
              width: kSessionFieldHeight,
              height: kSessionFieldHeight,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(6),
                color: Colors.white.withValues(alpha: 0.06),
                border: Border.all(color: AppColors.borderSubtle),
              ),
              child: Icon(
                Icons.folder_open_outlined,
                size: 16,
                color: AppColors.textSecondary,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class SessionCompactDropdown extends StatelessWidget {
  final String value;
  final List<String> items;
  final ValueChanged<String> onChanged;

  const SessionCompactDropdown({
    super.key,
    required this.value,
    required this.items,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final safeValue = items.contains(value) ? value : items.first;
    return Container(
      height: kSessionFieldHeight,
      alignment: Alignment.centerLeft,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: const Color(0xFF151221),
        borderRadius: BorderRadius.circular(5),
        border: Border.all(color: AppColors.borderSubtle),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: safeValue,
          isExpanded: true,
          isDense: true,
          alignment: AlignmentDirectional.centerStart,
          dropdownColor: const Color(0xFF211C30),
          style: TextStyle(
            fontSize: 12,
            height: 1.2,
            fontFamily: 'Menlo',
            color: AppColors.textPrimary,
          ),
          icon: Icon(
            Icons.keyboard_arrow_down_rounded,
            size: 16,
            color: AppColors.textSecondary,
          ),
          items: [
            for (final item in items)
              DropdownMenuItem(
                value: item,
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    item,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
          ],
          onChanged: (v) {
            if (v != null) onChanged(v);
          },
        ),
      ),
    );
  }
}

class SessionSwitchRow extends StatelessWidget {
  final String label;
  final String? description;
  final bool value;
  final ValueChanged<bool> onChanged;

  const SessionSwitchRow({
    super.key,
    required this.label,
    this.description,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 12,
                    fontFamily: 'Menlo',
                    color: AppColors.textPrimary,
                  ),
                ),
                if (description != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    description!,
                    style: TextStyle(
                      fontSize: 11,
                      color: AppColors.textMuted,
                    ),
                  ),
                ],
              ],
            ),
          ),
          Transform.scale(
            scale: 0.78,
            alignment: Alignment.centerRight,
            child: Switch(
              value: value,
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              activeThumbColor: Colors.white,
              activeTrackColor: AppColors.accentPurple,
              onChanged: onChanged,
            ),
          ),
        ],
      ),
    );
  }
}

class SessionAdvancedSectionView extends StatelessWidget {
  final String section;
  final SessionProtocol protocol;
  final SessionAdvancedSettings settings;
  final bool enableSftp;
  final ValueChanged<SessionAdvancedSettings> onChanged;
  final ValueChanged<bool> onToggleSftp;

  const SessionAdvancedSectionView({
    super.key,
    required this.section,
    required this.protocol,
    required this.settings,
    required this.enableSftp,
    required this.onChanged,
    required this.onToggleSftp,
  });

  @override
  Widget build(BuildContext context) {
    switch (section) {
      case 'Terminal':
        return protocol == SessionProtocol.tcp
            ? _buildTerminalLogging()
            : _buildTerminalKeyboard();
      case 'Terminal/Keyboard':
        return _buildTerminalKeyboard();
      case 'Terminal/Logging':
        return _buildTerminalLogging();
      case 'Window':
        return _buildWindowGeneral();
      case 'SSH/Proxy':
      case 'Telnet/Proxy':
      case 'Tcp/Proxy':
        return _buildProxySection();
      case 'SSH/Agent':
        return _buildSshAgent();
      case 'SSH/SFTP':
        return _buildSshSftp();
      case 'SSH/Tunnels':
        return _SshTunnelsEditor(
          key: const ValueKey('SSH/Tunnels'),
          tunnels: settings.tunnels,
          onChanged: (next) => onChanged(settings.copyWith(tunnels: next)),
        );
      default:
        return Center(
          child: Text(
            '$section options',
            style: TextStyle(fontSize: 12.5, color: AppColors.textMuted),
          ),
        );
    }
  }

  Widget _buildTerminalKeyboard() {
    return SingleChildScrollView(
      key: const ValueKey('Terminal/Keyboard'),
      padding: const EdgeInsets.fromLTRB(22, 18, 22, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SessionSectionHeader(
            title: 'Terminal / Keyboard',
            subtitle: 'Control key sequences sent to the remote shell',
          ),
          SessionFormRow(
            label: 'Backspace sends:',
            child: SessionCompactDropdown(
              value: settings.backspaceSends,
              items: const [
                'ASCII DEL (0x7F)',
                'Control-H (0x08)',
                'Escape Sequence',
              ],
              onChanged: (v) =>
                  onChanged(settings.copyWith(backspaceSends: v)),
            ),
          ),
          const SizedBox(height: 10),
          SessionFormRow(
            label: 'Delete sends:',
            child: SessionCompactDropdown(
              value: settings.deleteSends,
              items: const [
                'Escape Sequence',
                'ASCII DEL (0x7F)',
                'Control-H (0x08)',
              ],
              onChanged: (v) => onChanged(settings.copyWith(deleteSends: v)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTerminalLogging() {
    final enabled = settings.logOption != 'Log nothing';
    return SingleChildScrollView(
      key: const ValueKey('Terminal/Logging'),
      padding: const EdgeInsets.fromLTRB(22, 18, 22, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SessionSectionHeader(
            title: 'Terminal / Logging',
            subtitle: 'Session output capture and log file settings',
          ),
          SessionFormRow(
            label: 'Log option:',
            child: SessionCompactDropdown(
              value: settings.logOption,
              items: const [
                'Log nothing',
                'Log all session output',
                'Log printable output',
              ],
              onChanged: (v) => onChanged(settings.copyWith(logOption: v)),
            ),
          ),
          const SizedBox(height: 10),
          SessionFormRow(
            label: 'Log file:',
            child: SessionCompactInput(
              initialValue: settings.logFile,
              enabled: enabled,
              hint: '~/Logs/session_%Y%m%d_%H%M%S.log',
              onChanged: (v) => onChanged(settings.copyWith(logFile: v)),
            ),
          ),
          const SizedBox(height: 10),
          SessionFormRow(
            label: 'Log type:',
            child: SessionCompactDropdown(
              value: settings.logMode,
              items: const ['Append log file', 'Overwrite log file'],
              onChanged: (v) => onChanged(settings.copyWith(logMode: v)),
            ),
          ),
          const SizedBox(height: 10),
          SessionFormRow(
            label: 'Max size (MB):',
            child: SessionCompactInput(
              initialValue: settings.logMaxSizeMb.toString(),
              enabled: enabled,
              hint: '10',
              onChanged: (v) {
                final parsed = int.tryParse(v.trim());
                if (parsed != null && parsed > 0) {
                  onChanged(settings.copyWith(logMaxSizeMb: parsed));
                }
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildWindowGeneral() {
    return SingleChildScrollView(
      key: const ValueKey('Window'),
      padding: const EdgeInsets.fromLTRB(22, 18, 22, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SessionSectionHeader(
            title: 'Window',
            subtitle: 'Scrollback buffer and caret display settings',
          ),
          SessionFormRow(
            label: 'Buffer Lines:',
            child: SessionCompactInput(
              initialValue: settings.bufferLines.toString(),
              hint: '10000',
              onChanged: (v) {
                final parsed = int.tryParse(v.trim());
                if (parsed != null && parsed >= 100) {
                  onChanged(settings.copyWith(bufferLines: parsed));
                }
              },
            ),
          ),
          const SizedBox(height: 10),
          SessionFormRow(
            label: 'Caret Style:',
            child: SessionCompactDropdown(
              value: settings.caretStyle,
              items: const ['Block', 'Line', 'Underline'],
              onChanged: (v) => onChanged(settings.copyWith(caretStyle: v)),
            ),
          ),
          const SizedBox(height: 12),
          SessionSwitchRow(
            label: 'Blink',
            description: 'Enable blinking terminal caret',
            value: settings.caretBlink,
            onChanged: (v) => onChanged(settings.copyWith(caretBlink: v)),
          ),
        ],
      ),
    );
  }

  Widget _buildProxySection() {
    final isHostPort = settings.proxyType == 'HTTP' ||
        settings.proxyType == 'SOCKS5' ||
        settings.proxyType == 'Jump Server';
    final isCommand = settings.proxyType == 'ProxyCommand';

    return SingleChildScrollView(
      key: ValueKey('${protocol.name}/Proxy'),
      padding: const EdgeInsets.fromLTRB(22, 18, 22, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SessionSectionHeader(
            title: '${protocol.name.toUpperCase()} / Proxy',
            subtitle:
                'Route connection through HTTP, SOCKS5, ProxyCommand or Jump Server',
          ),
          SessionFormRow(
            label: 'Proxy Type:',
            child: SessionCompactDropdown(
              value: settings.proxyType,
              items: const [
                'None',
                'HTTP',
                'SOCKS5',
                'ProxyCommand',
                'Jump Server',
              ],
              onChanged: (v) => onChanged(settings.copyWith(proxyType: v)),
            ),
          ),
          if (isHostPort) ...[
            const SizedBox(height: 10),
            SessionFormRow(
              label: 'Proxy Host:',
              child: SessionCompactInput(
                initialValue: settings.proxyHost,
                hint: '127.0.0.1',
                onChanged: (v) => onChanged(settings.copyWith(proxyHost: v)),
              ),
            ),
            const SizedBox(height: 10),
            SessionFormRow(
              label: 'Proxy Port:',
              child: SessionCompactInput(
                initialValue: settings.proxyPort.toString(),
                hint: '1080',
                onChanged: (v) {
                  final parsed = int.tryParse(v.trim());
                  if (parsed != null && parsed > 0 && parsed <= 65535) {
                    onChanged(settings.copyWith(proxyPort: parsed));
                  }
                },
              ),
            ),
            const SizedBox(height: 10),
            SessionFormRow(
              label: 'Username:',
              child: SessionCompactInput(
                initialValue: settings.proxyUsername,
                hint: 'Optional',
                onChanged: (v) =>
                    onChanged(settings.copyWith(proxyUsername: v)),
              ),
            ),
            const SizedBox(height: 10),
            SessionFormRow(
              label: 'Password:',
              child: SessionCompactInput(
                initialValue: settings.proxyPassword,
                obscureText: true,
                hint: 'Optional',
                onChanged: (v) =>
                    onChanged(settings.copyWith(proxyPassword: v)),
              ),
            ),
          ],
          if (isCommand) ...[
            const SizedBox(height: 10),
            SessionFormRow(
              label: 'Proxy Command:',
              child: SessionCompactInput(
                initialValue: settings.proxyCommand,
                hint: 'ssh -W %h:%p bastion',
                onChanged: (v) =>
                    onChanged(settings.copyWith(proxyCommand: v)),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildSshAgent() {
    return SingleChildScrollView(
      key: const ValueKey('SSH/Agent'),
      padding: const EdgeInsets.fromLTRB(22, 18, 22, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SessionSectionHeader(
            title: 'SSH / Agent',
            subtitle: 'SSH authentication agent and agent forwarding',
          ),
          SessionSwitchRow(
            label: 'Enable SSH Agent',
            description: 'Use local SSH agent keys during authentication',
            value: settings.enableAgent,
            onChanged: (v) => onChanged(settings.copyWith(enableAgent: v)),
          ),
          SessionSwitchRow(
            label: 'Allow Agent Forwarding',
            description: 'Forward SSH agent socket to remote host (-A)',
            value: settings.forwardAgent,
            onChanged: (v) => onChanged(settings.copyWith(forwardAgent: v)),
          ),
        ],
      ),
    );
  }

  Widget _buildSshSftp() {
    return SingleChildScrollView(
      key: const ValueKey('SSH/SFTP'),
      padding: const EdgeInsets.fromLTRB(22, 18, 22, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SessionSectionHeader(
            title: 'SSH / SFTP',
            subtitle: 'SFTP subsystem and file permission defaults',
          ),
          SessionSwitchRow(
            label: 'Enable SFTP',
            description: 'Open SFTP file pane automatically on connect',
            value: enableSftp,
            onChanged: onToggleSftp,
          ),
          SessionSwitchRow(
            label: 'Fix invalid path characters',
            description: 'Sanitize unsupported filename characters locally',
            value: settings.sftpFixInvalidPath,
            onChanged: (v) =>
                onChanged(settings.copyWith(sftpFixInvalidPath: v)),
          ),
          const SizedBox(height: 10),
          SessionFormRow(
            label: 'Directory mode:',
            child: SessionCompactInput(
              initialValue: settings.sftpDirPermissions,
              hint: '755',
              onChanged: (v) =>
                  onChanged(settings.copyWith(sftpDirPermissions: v)),
            ),
          ),
          const SizedBox(height: 10),
          SessionFormRow(
            label: 'File mode:',
            child: SessionCompactInput(
              initialValue: settings.sftpFilePermissions,
              hint: '644',
              onChanged: (v) =>
                  onChanged(settings.copyWith(sftpFilePermissions: v)),
            ),
          ),
        ],
      ),
    );
  }
}

class _SshTunnelsEditor extends StatefulWidget {
  final List<SshTunnelRule> tunnels;
  final ValueChanged<List<SshTunnelRule>> onChanged;

  const _SshTunnelsEditor({
    super.key,
    required this.tunnels,
    required this.onChanged,
  });

  @override
  State<_SshTunnelsEditor> createState() => _SshTunnelsEditorState();
}

class _SshTunnelsEditorState extends State<_SshTunnelsEditor> {
  String _type = 'Local';
  final _listenCtrl = TextEditingController(text: '8080');
  final _targetHostCtrl = TextEditingController(text: '127.0.0.1');
  final _targetPortCtrl = TextEditingController(text: '80');

  @override
  void dispose() {
    _listenCtrl.dispose();
    _targetHostCtrl.dispose();
    _targetPortCtrl.dispose();
    super.dispose();
  }

  void _addTunnel() {
    final listen = int.tryParse(_listenCtrl.text.trim()) ?? 8080;
    final targetPort = int.tryParse(_targetPortCtrl.text.trim()) ?? 80;
    final targetHost = _targetHostCtrl.text.trim().isEmpty
        ? '127.0.0.1'
        : _targetHostCtrl.text.trim();

    final next = [
      ...widget.tunnels,
      SshTunnelRule(
        type: _type,
        listenPort: listen.clamp(1, 65535),
        targetHost: _type == 'Dynamic' ? 'SOCKS5' : targetHost,
        targetPort: _type == 'Dynamic' ? 0 : targetPort.clamp(1, 65535),
      ),
    ];
    widget.onChanged(next);
  }

  @override
  Widget build(BuildContext context) {
    final isDynamic = _type == 'Dynamic';
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(22, 18, 22, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SessionSectionHeader(
            title: 'SSH / Tunnels',
            subtitle:
                'Local (-L), Remote (-R) and Dynamic SOCKS5 (-D) port forwarding',
          ),
          SessionFormRow(
            label: 'Type:',
            child: SessionCompactDropdown(
              value: _type,
              items: const ['Local', 'Remote', 'Dynamic'],
              onChanged: (v) => setState(() => _type = v),
            ),
          ),
          const SizedBox(height: 10),
          SessionFormRow(
            label: 'Listening Port:',
            child: SessionCompactInput(
              controller: _listenCtrl,
              hint: '8080',
            ),
          ),
          if (!isDynamic) ...[
            const SizedBox(height: 10),
            SessionFormRow(
              label: 'Target Host:',
              child: SessionCompactInput(
                controller: _targetHostCtrl,
                hint: '127.0.0.1',
              ),
            ),
            const SizedBox(height: 10),
            SessionFormRow(
              label: 'Target Port:',
              child: SessionCompactInput(
                controller: _targetPortCtrl,
                hint: '80',
              ),
            ),
          ],
          const SizedBox(height: 10),
          Align(
            alignment: Alignment.centerRight,
            child: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.textPrimary,
                side: BorderSide(color: AppColors.borderMedium),
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              ),
              onPressed: _addTunnel,
              icon: const Icon(Icons.add_rounded, size: 15),
              label: const Text('Add Tunnel', style: TextStyle(fontSize: 12)),
            ),
          ),
          const SizedBox(height: 12),
          Container(
            decoration: BoxDecoration(
              color: const Color(0xFF151221),
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: AppColors.borderSubtle),
            ),
            child: widget.tunnels.isEmpty
                ? Padding(
                    padding: const EdgeInsets.all(14),
                    child: Text(
                      'No port forwarding rules configured.',
                      style: TextStyle(fontSize: 12, color: AppColors.textMuted),
                    ),
                  )
                : Column(
                    children: [
                      for (var i = 0; i < widget.tunnels.length; i++)
                        ListTile(
                          dense: true,
                          visualDensity: VisualDensity.compact,
                          title: Text(
                            widget.tunnels[i].type == 'Dynamic'
                                ? '[Dynamic] 127.0.0.1:${widget.tunnels[i].listenPort} -> SOCKS5'
                                : '[${widget.tunnels[i].type}] :${widget.tunnels[i].listenPort} -> ${widget.tunnels[i].targetHost}:${widget.tunnels[i].targetPort}',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontFamily: 'Menlo',
                              color: AppColors.textPrimary,
                            ),
                          ),
                          trailing: IconButton(
                            icon: Icon(
                              Icons.delete_outline_rounded,
                              size: 16,
                              color: AppColors.textMuted,
                            ),
                            onPressed: () {
                              final next =
                                  List<SshTunnelRule>.from(widget.tunnels)
                                    ..removeAt(i);
                              widget.onChanged(next);
                            },
                          ),
                        ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}
