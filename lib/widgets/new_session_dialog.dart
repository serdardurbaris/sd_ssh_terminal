import 'dart:io' show Platform;
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sd_ssh_terminal/models/ssh_models.dart';
import 'package:sd_ssh_terminal/services/onekey_store.dart';
import 'package:sd_ssh_terminal/theme/app_theme.dart';
import 'package:sd_ssh_terminal/widgets/session_advanced_sections.dart';

class NewSessionResult {
  final SavedHost host;
  final bool connectNow;

  const NewSessionResult({required this.host, required this.connectNow});
}

class NewSessionDialog extends StatefulWidget {
  final SavedHost? existing;
  final OneKeyStore? oneKeyStore;
  final VoidCallback? onManageOneKeys;

  const NewSessionDialog({
    super.key,
    this.existing,
    this.oneKeyStore,
    this.onManageOneKeys,
  });

  @override
  State<NewSessionDialog> createState() => _NewSessionDialogState();
}

typedef _TreeSection = ({String id, List<String> children});

class _NewSessionDialogState extends State<NewSessionDialog> {
  SessionProtocol _protocol = SessionProtocol.ssh;
  String _selectedSection = 'Session';
  final Set<String> _expandedGroups = {
    'Terminal',
    'Window',
    'Shell',
    'SSH',
    'Telnet',
    'Tcp',
    'Serial',
  };

  late final TextEditingController _hostCtrl;
  late final TextEditingController _portCtrl;
  late final TextEditingController _labelCtrl;
  late final TextEditingController _groupCtrl;
  late final TextEditingController _descCtrl;
  late final TextEditingController _userCtrl;
  late final TextEditingController _passwordCtrl;
  late final TextEditingController _keyPathCtrl;
  late final TextEditingController _keepaliveCtrl;
  late final TextEditingController _startupCmdCtrl;

  // Shell / Process controllers
  late final TextEditingController _shellProgramCtrl;
  late final TextEditingController _shellArgsCtrl;
  late final TextEditingController _workingDirCtrl;
  late final TextEditingController _envVarsCtrl;

  // Serial controllers
  late final TextEditingController _serialPortCtrl;

  String _oneKey = 'None';
  String _term = 'xterm-256color';
  String _charset = 'UTF-8';
  String _dataType = 'Text';
  bool _enableSftp = true;
  bool _localEcho = false;
  AuthMethod _authMethod = AuthMethod.password;
  int _labelColor = 0xFF38BDF8;

  // Serial parameters
  String _baudRate = '115200';
  String _dataBits = '8';
  String _parity = 'None';
  String _stopBits = '1';
  String _flowControl = 'None';
  SessionAdvancedSettings _advanced = const SessionAdvancedSettings();

  static const List<int> _tagColors = [
    0xFF38BDF8,
    0xFF9B4DFF,
    0xFFFF5EC4,
    0xFF34D399,
    0xFFFBBF24,
    0xFFF87171,
  ];

  static const List<String> _shellPresets = [
    '/bin/zsh',
    '/bin/bash',
    '/bin/sh',
    'pwsh',
  ];

  static const List<String> _termOptions = [
    'xterm-256color',
    'xterm',
    'vt100',
    'vt220',
    'vt340',
    'vt420',
    'vt520',
    'screen-256color',
  ];

  static const List<String> _charsetOptions = [
    'UTF-8',
    'ISO-8859-1',
    'ASCII',
  ];

  static const List<String> _baudRateOptions = [
    '1200',
    '2400',
    '4800',
    '9600',
    '19200',
    '38400',
    '57600',
    '115200',
    '230400',
    '460800',
    '921600',
  ];

  static const List<String> _dataBitsOptions = ['5', '6', '7', '8'];
  static const List<String> _parityOptions = [
    'None',
    'Odd',
    'Even',
    'Mark',
    'Space',
  ];
  static const List<String> _stopBitsOptions = ['1', '1.5', '2'];
  static const List<String> _flowControlOptions = [
    'None',
    'RTS/CTS',
    'XON/XOFF',
  ];

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _protocol = e?.protocol ?? SessionProtocol.ssh;
    final initialHost = e != null
        ? (e.username.isNotEmpty ? '${e.username}@${e.host}' : e.host)
        : '';
    _hostCtrl = TextEditingController(text: initialHost);
    _portCtrl = TextEditingController(
      text: (e?.port ?? _defaultPortFor(_protocol)).toString(),
    );
    _labelCtrl = TextEditingController(text: e?.name ?? '');
    _groupCtrl = TextEditingController(text: e?.group ?? '');
    _descCtrl = TextEditingController(text: e?.description ?? '');
    _userCtrl = TextEditingController(text: e?.username ?? 'root');
    _passwordCtrl = TextEditingController(text: e?.password ?? '');
    _keyPathCtrl =
        TextEditingController(text: e?.keyPath ?? '~/.ssh/id_ed25519');
    _keepaliveCtrl =
        TextEditingController(text: (e?.keepaliveSeconds ?? 30).toString());
    _startupCmdCtrl = TextEditingController(text: e?.startupCommand ?? '');

    _shellProgramCtrl =
        TextEditingController(text: e?.shellProgram ?? '/bin/zsh');
    _shellArgsCtrl = TextEditingController(text: e?.shellArguments ?? '');
    _workingDirCtrl = TextEditingController(text: e?.workingDirectory ?? '~');
    _envVarsCtrl = TextEditingController(text: e?.environmentVariables ?? '');

    _serialPortCtrl =
        TextEditingController(text: e?.serialPort ?? '/dev/cu.usbserial');

    _oneKey = e?.oneKey ?? 'None';
    _term = e?.term ?? 'xterm-256color';
    _charset = e?.charset ?? 'UTF-8';
    _dataType = e?.dataType ?? 'Text';
    _enableSftp = e?.enableSftp ?? true;
    _localEcho = e?.localEcho ?? false;
    _authMethod = e?.authMethod ?? AuthMethod.password;
    _labelColor = e?.labelColor ?? 0xFF38BDF8;

    _baudRate = (e?.baudRate ?? 115200).toString();
    _dataBits = (e?.dataBits ?? 8).toString();
    _parity = e?.parity ?? 'None';
    _stopBits = e?.stopBits ?? '1';
    _flowControl = e?.flowControl ?? 'None';
    _advanced = e?.advanced ?? const SessionAdvancedSettings();
    widget.oneKeyStore?.addListener(_onOneKeyStoreChanged);
  }

  @override
  void didUpdateWidget(covariant NewSessionDialog oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.oneKeyStore != widget.oneKeyStore) {
      oldWidget.oneKeyStore?.removeListener(_onOneKeyStoreChanged);
      widget.oneKeyStore?.addListener(_onOneKeyStoreChanged);
    }
  }

  void _onOneKeyStoreChanged() {
    if (!mounted) return;
    final options = widget.oneKeyStore?.dropdownOptions ?? const ['None'];
    setState(() {
      if (!options.contains(_oneKey)) {
        _oneKey = 'None';
      }
    });
  }

  @override
  void dispose() {
    widget.oneKeyStore?.removeListener(_onOneKeyStoreChanged);
    _hostCtrl.dispose();
    _portCtrl.dispose();
    _labelCtrl.dispose();
    _groupCtrl.dispose();
    _descCtrl.dispose();
    _userCtrl.dispose();
    _passwordCtrl.dispose();
    _keyPathCtrl.dispose();
    _keepaliveCtrl.dispose();
    _startupCmdCtrl.dispose();
    _shellProgramCtrl.dispose();
    _shellArgsCtrl.dispose();
    _workingDirCtrl.dispose();
    _envVarsCtrl.dispose();
    _serialPortCtrl.dispose();
    super.dispose();
  }

  static int _defaultPortFor(SessionProtocol protocol) {
    switch (protocol) {
      case SessionProtocol.ssh:
        return 22;
      case SessionProtocol.telnet:
        return 23;
      case SessionProtocol.tcp:
        return 8080;
      case SessionProtocol.shell:
      case SessionProtocol.serial:
        return 0;
    }
  }

  List<_TreeSection> _treeSectionsFor(SessionProtocol protocol) {
    const windowSection = (id: 'Window', children: <String>[]);
    const terminalFull = (
      id: 'Terminal',
      children: ['Keyboard', 'Logging'],
    );
    const terminalLoggingOnly = (
      id: 'Terminal',
      children: ['Logging'],
    );

    switch (protocol) {
      case SessionProtocol.shell:
        return [
          (id: 'Session', children: []),
          (id: 'Shell', children: ['Process']),
          terminalFull,
          windowSection,
        ];
      case SessionProtocol.ssh:
        return [
          (id: 'Session', children: []),
          (
            id: 'SSH',
            children: [
              'Connection',
              'Authentication',
              'Agent',
              'Proxy',
              'SFTP',
              'Tunnels',
            ],
          ),
          terminalFull,
          windowSection,
        ];
      case SessionProtocol.telnet:
        return [
          (id: 'Session', children: []),
          (id: 'Telnet', children: ['Connection', 'Proxy']),
          terminalFull,
          windowSection,
        ];
      case SessionProtocol.tcp:
        return [
          (id: 'Session', children: []),
          (id: 'Tcp', children: ['Connection', 'Proxy']),
          terminalLoggingOnly,
          windowSection,
        ];
      case SessionProtocol.serial:
        return [
          (id: 'Session', children: []),
          (id: 'Serial', children: ['Connection']),
          terminalFull,
          windowSection,
        ];
    }
  }

  bool _sectionExists(SessionProtocol protocol, String section) {
    for (final item in _treeSectionsFor(protocol)) {
      if (item.id == section) return true;
      for (final child in item.children) {
        if ('${item.id}/$child' == section) return true;
      }
    }
    return false;
  }

  void _selectProtocol(SessionProtocol next) {
    if (_protocol == next) return;
    setState(() {
      final prevDefault = _defaultPortFor(_protocol);
      final nextDefault = _defaultPortFor(next);
      final currentPortText = _portCtrl.text.trim();
      final currentPort = int.tryParse(currentPortText);
      if (nextDefault > 0 &&
          (currentPortText.isEmpty ||
              currentPort == null ||
              currentPort == 0 ||
              currentPort == prevDefault)) {
        _portCtrl.text = nextDefault.toString();
      }

      _protocol = next;
      if (!_sectionExists(next, _selectedSection)) {
        _selectedSection = 'Session';
      }
    });
  }

  void _stepPort(int delta) {
    final fallback = _defaultPortFor(_protocol).clamp(1, 65535);
    final current = int.tryParse(_portCtrl.text.trim()) ?? fallback;
    final next = (current + delta).clamp(1, 65535);
    setState(() => _portCtrl.text = next.toString());
  }

  bool get _canSubmit {
    switch (_protocol) {
      case SessionProtocol.shell:
        return _shellProgramCtrl.text.trim().isNotEmpty;
      case SessionProtocol.serial:
        return _serialPortCtrl.text.trim().isNotEmpty;
      case SessionProtocol.ssh:
      case SessionProtocol.telnet:
      case SessionProtocol.tcp:
        return _hostCtrl.text.trim().isNotEmpty;
    }
  }

  SavedHost? _buildHost() {
    if (!_canSubmit) return null;

    final id = widget.existing?.id ??
        DateTime.now().microsecondsSinceEpoch.toString();

    if (_protocol == SessionProtocol.shell) {
      final program = _shellProgramCtrl.text.trim();
      final baseName = program.split('/').last;
      final displayName = _labelCtrl.text.trim().isEmpty
          ? (baseName.isNotEmpty ? baseName : program)
          : _labelCtrl.text.trim();

      return SavedHost(
        id: id,
        name: displayName,
        host: program,
        port: 0,
        username: '',
        protocol: SessionProtocol.shell,
        group: _groupCtrl.text.trim(),
        term: _term,
        charset: _charset,
        description: _descCtrl.text.trim(),
        enableSftp: false,
        labelColor: _labelColor,
        startupCommand: _startupCmdCtrl.text.trim(),
        shellProgram: program,
        shellArguments: _shellArgsCtrl.text.trim(),
        workingDirectory: _workingDirCtrl.text.trim().isEmpty
            ? '~'
            : _workingDirCtrl.text.trim(),
        environmentVariables: _envVarsCtrl.text.trim(),
        advanced: _advanced,
      );
    }

    if (_protocol == SessionProtocol.serial) {
      final serialPort = _serialPortCtrl.text.trim();
      final displayName =
          _labelCtrl.text.trim().isEmpty ? serialPort : _labelCtrl.text.trim();

      return SavedHost(
        id: id,
        name: displayName,
        host: serialPort,
        port: 0,
        username: '',
        protocol: SessionProtocol.serial,
        group: _groupCtrl.text.trim(),
        term: _term,
        charset: _charset,
        dataType: _dataType,
        description: _descCtrl.text.trim(),
        enableSftp: false,
        labelColor: _labelColor,
        serialPort: serialPort,
        baudRate: int.tryParse(_baudRate) ?? 115200,
        dataBits: int.tryParse(_dataBits) ?? 8,
        parity: _parity,
        stopBits: _stopBits,
        flowControl: _flowControl,
        advanced: _advanced,
      );
    }

    final rawHost = _hostCtrl.text.trim();
    var parsedUser = _protocol == SessionProtocol.tcp ? '' : _userCtrl.text.trim();
    var parsedHost = rawHost;
    if (_protocol != SessionProtocol.tcp && rawHost.contains('@')) {
      final idx = rawHost.indexOf('@');
      final u = rawHost.substring(0, idx).trim();
      final h = rawHost.substring(idx + 1).trim();
      if (u.isNotEmpty) parsedUser = u;
      if (h.isNotEmpty) parsedHost = h;
    }
    if (_protocol == SessionProtocol.ssh && parsedUser.isEmpty) {
      parsedUser = 'root';
    }

    final displayName =
        _labelCtrl.text.trim().isEmpty ? parsedHost : _labelCtrl.text.trim();
    final port = int.tryParse(_portCtrl.text.trim()) ?? _defaultPortFor(_protocol);

    return SavedHost(
      id: id,
      name: displayName,
      host: parsedHost,
      port: port,
      username: parsedUser,
      authMethod: _protocol == SessionProtocol.ssh
          ? _authMethod
          : AuthMethod.password,
      keyPath: _protocol == SessionProtocol.ssh &&
              _keyPathCtrl.text.trim().isNotEmpty
          ? _keyPathCtrl.text.trim()
          : null,
      password: _protocol == SessionProtocol.ssh &&
              _passwordCtrl.text.isNotEmpty
          ? _passwordCtrl.text
          : null,
      protocol: _protocol,
      group: _groupCtrl.text.trim(),
      term: _protocol == SessionProtocol.tcp ? 'xterm-256color' : _term,
      charset: _charset,
      description: _descCtrl.text.trim(),
      enableSftp: _protocol == SessionProtocol.ssh ? _enableSftp : false,
      labelColor: _labelColor,
      keepaliveSeconds: int.tryParse(_keepaliveCtrl.text.trim()) ?? 30,
      oneKey: _protocol == SessionProtocol.tcp ? 'None' : _oneKey,
      dataType: _protocol == SessionProtocol.tcp ? _dataType : 'Text',
      localEcho: (_protocol == SessionProtocol.telnet ||
              _protocol == SessionProtocol.tcp)
          ? _localEcho
          : false,
      startupCommand: _protocol == SessionProtocol.ssh
          ? _startupCmdCtrl.text.trim()
          : '',
      advanced: _advanced,
    );
  }

  void _submit({required bool connectNow}) {
    final host = _buildHost();
    if (host == null) return;
    Navigator.of(context).pop(
      NewSessionResult(host: host, connectNow: connectNow),
    );
  }

  double _left = 0;
  double _top = 0;
  double _width = 820;
  double _height = 620;
  bool _boundsInitialized = false;

  static const double _minWidth = 620;
  static const double _minHeight = 440;
  static const double _hitOutset = 6.0;

  void _initBoundsIfNeeded(Size viewport) {
    if (_boundsInitialized) return;
    _width =
        _width.clamp(_minWidth, (viewport.width - 32).clamp(_minWidth, 1400));
    _height = _height.clamp(
        _minHeight, (viewport.height - 32).clamp(_minHeight, 1000));
    _left = ((viewport.width - _width) / 2).clamp(8, viewport.width - 120);
    _top = ((viewport.height - _height) / 2).clamp(8, viewport.height - 60);
    _boundsInitialized = true;
  }

  void _dragWindow(Offset delta, Size viewport) {
    setState(() {
      _left = (_left + delta.dx).clamp(-_width + 120, viewport.width - 120);
      _top = (_top + delta.dy).clamp(0.0, viewport.height - 44);
    });
  }

  void _resizeWindow({
    required Offset delta,
    required Size viewport,
    bool left = false,
    bool right = false,
    bool top = false,
    bool bottom = false,
  }) {
    setState(() {
      var newLeft = _left;
      var newTop = _top;
      var newWidth = _width;
      var newHeight = _height;

      if (right) {
        final maxW = math.max(_minWidth, viewport.width - _left);
        newWidth = (_width + delta.dx).clamp(_minWidth, maxW);
      }
      if (bottom) {
        final maxH = math.max(_minHeight, viewport.height - _top);
        newHeight = (_height + delta.dy).clamp(_minHeight, maxH);
      }
      if (left) {
        final maxW = math.max(_minWidth, _left + _width);
        final targetWidth = (_width - delta.dx).clamp(_minWidth, maxW);
        newLeft = _left + (_width - targetWidth);
        newWidth = targetWidth;
      }
      if (top) {
        final maxH = math.max(_minHeight, _top + _height);
        final targetHeight = (_height - delta.dy).clamp(_minHeight, maxH);
        newTop = _top + (_height - targetHeight);
        newHeight = targetHeight;
      }

      _left = newLeft;
      _top = newTop;
      _width = newWidth;
      _height = newHeight;
    });
  }

  @override
  Widget build(BuildContext context) {
    final canSubmit = _canSubmit;

    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: EdgeInsets.zero,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final viewport = constraints.biggest;
          _initBoundsIfNeeded(viewport);

          return Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned(
                left: _left - _hitOutset,
                top: _top - _hitOutset,
                width: _width + _hitOutset * 2,
                height: _height + _hitOutset * 2,
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: Padding(
                        padding: const EdgeInsets.all(_hitOutset),
                        child: Container(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(12),
                            color: const Color(0xFF1D192B),
                            border: Border.all(color: AppColors.borderMedium),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.6),
                                blurRadius: 36,
                                offset: const Offset(0, 16),
                              ),
                            ],
                          ),
                          child: Column(
                            children: [
                          // Draggable title bar
                          MouseRegion(
                            cursor: SystemMouseCursors.grab,
                            child: GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onPanUpdate: (d) =>
                                  _dragWindow(d.delta, viewport),
                              child: Container(
                                height: 36,
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 14),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF252036),
                                  borderRadius: const BorderRadius.vertical(
                                    top: Radius.circular(12),
                                  ),
                                  border: Border(
                                    bottom: BorderSide(
                                      color: AppColors.borderSubtle,
                                    ),
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    const Spacer(),
                                    Text(
                                      widget.existing == null
                                          ? 'New Session'
                                          : 'Edit Session',
                                      style: TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w600,
                                        color: AppColors.textPrimary,
                                      ),
                                    ),
                                    const Spacer(),
                                    InkWell(
                                      borderRadius: BorderRadius.circular(4),
                                      onTap: () => Navigator.of(context).pop(),
                                      child: Icon(
                                        Icons.close_rounded,
                                        size: 16,
                                        color: AppColors.textSecondary,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                          // Top protocol tabs (Shell | SSH | Telnet | Tcp | Serial)
                          Container(
                            height: 32,
                            decoration: BoxDecoration(
                              color: const Color(0xFF211C30),
                              border: Border(
                                bottom:
                                    BorderSide(color: AppColors.borderSubtle),
                              ),
                            ),
                            child: Row(
                              children: [
                                _buildProtocolTab(
                                    'Shell', SessionProtocol.shell),
                                _buildProtocolTab('SSH', SessionProtocol.ssh),
                                _buildProtocolTab(
                                    'Telnet', SessionProtocol.telnet),
                                _buildProtocolTab('Tcp', SessionProtocol.tcp),
                                _buildProtocolTab(
                                    'Serial', SessionProtocol.serial),
                              ],
                            ),
                          ),
                          // Split body: Left tree + Right form
                          Expanded(
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                _buildLeftTree(),
                                Container(
                                    width: 1, color: AppColors.borderSubtle),
                                Expanded(
                                  child: Align(
                                    alignment: Alignment.topCenter,
                                    child: _buildRightForm(),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          // Bottom action bar
                          Container(
                            height: 48,
                            padding: const EdgeInsets.symmetric(horizontal: 14),
                            decoration: BoxDecoration(
                              color: const Color(0xFF1A1626),
                              borderRadius: const BorderRadius.vertical(
                                bottom: Radius.circular(12),
                              ),
                              border: Border(
                                top: BorderSide(color: AppColors.borderSubtle),
                              ),
                            ),
                            child: Row(
                              children: [
                                OutlinedButton(
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: AppColors.textSecondary,
                                    side: BorderSide(
                                        color: AppColors.borderMedium),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 8,
                                    ),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                  ),
                                  onPressed: () {
                                    setState(
                                        () => _selectedSection = 'Session');
                                  },
                                  child: const Text(
                                    'Edit Default Settings...',
                                    style: TextStyle(fontSize: 12),
                                  ),
                                ),
                                const Spacer(),
                                OutlinedButton(
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: AppColors.textPrimary,
                                    side: BorderSide(
                                        color: AppColors.borderMedium),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 16,
                                      vertical: 8,
                                    ),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                  ),
                                  onPressed: () => Navigator.of(context).pop(),
                                  child: const Text(
                                    'Cancel',
                                    style: TextStyle(fontSize: 12),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                OutlinedButton(
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: canSubmit
                                        ? AppColors.textPrimary
                                        : AppColors.textMuted,
                                    side: BorderSide(
                                        color: AppColors.borderMedium),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 16,
                                      vertical: 8,
                                    ),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                  ),
                                  onPressed: canSubmit
                                      ? () => _submit(connectNow: false)
                                      : null,
                                  child: const Text(
                                    'Save',
                                    style: TextStyle(fontSize: 12),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                ElevatedButton(
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: AppColors.accentPurple,
                                    disabledBackgroundColor:
                                        Colors.white.withValues(alpha: 0.08),
                                    foregroundColor: Colors.white,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 18,
                                      vertical: 8,
                                    ),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                  ),
                                  onPressed: canSubmit
                                      ? () => _submit(connectNow: true)
                                      : null,
                                  child: const Text(
                                    'Connect',
                                    style: TextStyle(fontSize: 12),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    ),
                    ),
                    ..._buildResizeHandles(viewport),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  List<Widget> _buildResizeHandles(Size viewport) {
    const edge = 12.0;
    const corner = 20.0;
    return [
      _ResizeHandle(
        left: 0,
        top: corner,
        bottom: corner,
        width: edge,
        cursor: SystemMouseCursors.resizeLeftRight,
        onDrag: (d) =>
            _resizeWindow(delta: d, viewport: viewport, left: true),
      ),
      _ResizeHandle(
        right: 0,
        top: corner,
        bottom: corner,
        width: edge,
        cursor: SystemMouseCursors.resizeLeftRight,
        onDrag: (d) =>
            _resizeWindow(delta: d, viewport: viewport, right: true),
      ),
      _ResizeHandle(
        left: corner,
        right: corner,
        top: 0,
        height: edge,
        cursor: SystemMouseCursors.resizeUpDown,
        onDrag: (d) =>
            _resizeWindow(delta: d, viewport: viewport, top: true),
      ),
      _ResizeHandle(
        left: corner,
        right: corner,
        bottom: 0,
        height: edge,
        cursor: SystemMouseCursors.resizeUpDown,
        onDrag: (d) =>
            _resizeWindow(delta: d, viewport: viewport, bottom: true),
      ),
      _ResizeHandle(
        left: 0,
        top: 0,
        width: corner,
        height: corner,
        cursor: const _NativeCornerCursor(
          position: 'topLeft',
          fallback: SystemMouseCursors.resizeUpLeftDownRight,
        ),
        onDrag: (d) => _resizeWindow(
            delta: d, viewport: viewport, left: true, top: true),
      ),
      _ResizeHandle(
        right: 0,
        top: 0,
        width: corner,
        height: corner,
        cursor: const _NativeCornerCursor(
          position: 'topRight',
          fallback: SystemMouseCursors.resizeUpRightDownLeft,
        ),
        onDrag: (d) => _resizeWindow(
            delta: d, viewport: viewport, right: true, top: true),
      ),
      _ResizeHandle(
        left: 0,
        bottom: 0,
        width: corner,
        height: corner,
        cursor: const _NativeCornerCursor(
          position: 'bottomLeft',
          fallback: SystemMouseCursors.resizeUpRightDownLeft,
        ),
        onDrag: (d) => _resizeWindow(
            delta: d, viewport: viewport, left: true, bottom: true),
      ),
      _ResizeHandle(
        right: 0,
        bottom: 0,
        width: corner,
        height: corner,
        cursor: const _NativeCornerCursor(
          position: 'bottomRight',
          fallback: SystemMouseCursors.resizeUpLeftDownRight,
        ),
        onDrag: (d) => _resizeWindow(
            delta: d, viewport: viewport, right: true, bottom: true),
      ),
    ];
  }

  Widget _buildProtocolTab(String label, SessionProtocol protocol) {
    final isActive = _protocol == protocol;
    return Expanded(
      child: InkWell(
        onTap: () => _selectProtocol(protocol),
        child: Container(
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: isActive ? const Color(0xFF1A1626) : Colors.transparent,
            border: Border(
              right: BorderSide(color: AppColors.borderSubtle),
              bottom: isActive
                  ? BorderSide(color: AppColors.accentPurple, width: 2)
                  : BorderSide.none,
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: isActive ? FontWeight.w600 : FontWeight.w400,
              color: isActive ? Colors.white : AppColors.textSecondary,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildLeftTree() {
    final sections = _treeSectionsFor(_protocol);
    return Container(
      width: 220,
      color: const Color(0xFF191525),
      child: ListView(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
        children: [
          for (final item in sections) ...[
            _buildTreeRow(
              label: item.id,
              hasChildren: item.children.isNotEmpty,
              isExpanded: _expandedGroups.contains(item.id),
              isSelected: _selectedSection == item.id,
              indent: 0,
              onTap: () {
                setState(() {
                  _selectedSection = item.id;
                  if (item.children.isNotEmpty) {
                    if (_expandedGroups.contains(item.id)) {
                      _expandedGroups.remove(item.id);
                    } else {
                      _expandedGroups.add(item.id);
                    }
                  }
                });
              },
            ),
            if (item.children.isNotEmpty && _expandedGroups.contains(item.id))
              for (final child in item.children)
                _buildTreeRow(
                  label: child,
                  hasChildren: false,
                  isExpanded: false,
                  isSelected: _selectedSection == '${item.id}/$child',
                  indent: 22,
                  onTap: () =>
                      setState(() => _selectedSection = '${item.id}/$child'),
                ),
          ],
        ],
      ),
    );
  }

  Widget _buildTreeRow({
    required String label,
    required bool hasChildren,
    required bool isExpanded,
    required bool isSelected,
    required double indent,
    required VoidCallback onTap,
  }) {
    return InkWell(
      borderRadius: BorderRadius.circular(5),
      onTap: onTap,
      child: Container(
        height: 26,
        padding: EdgeInsets.only(left: 8 + indent, right: 8),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(5),
          color: isSelected
              ? AppColors.accentPurple.withValues(alpha: 0.28)
              : Colors.transparent,
        ),
        child: Row(
          children: [
            if (hasChildren)
              Icon(
                isExpanded
                    ? Icons.arrow_drop_down_rounded
                    : Icons.arrow_right_rounded,
                size: 16,
                color: AppColors.textSecondary,
              )
            else
              const SizedBox(width: 16),
            const SizedBox(width: 4),
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  fontFamily: 'Menlo',
                  color: isSelected ? Colors.white : AppColors.textSecondary,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRightForm() {
    switch (_selectedSection) {
      case 'Session':
        return _buildSessionForm();
      case 'Shell':
      case 'Shell/Process':
        return _buildShellProcessForm();
      case 'SSH/Authentication':
        return _buildAuthForm();
      case 'SSH':
      case 'SSH/Connection':
        return _buildSshConnectionForm();
      case 'Telnet':
      case 'Telnet/Connection':
        return _buildTelnetConnectionForm();
      case 'Tcp':
      case 'Tcp/Connection':
        return _buildTcpConnectionForm();
      case 'Serial':
      case 'Serial/Connection':
        return _buildSerialConnectionForm();
      default:
        return SessionAdvancedSectionView(
          section: _selectedSection,
          protocol: _protocol,
          settings: _advanced,
          enableSftp: _enableSftp,
          onChanged: (next) => setState(() => _advanced = next),
          onToggleSftp: (v) => setState(() => _enableSftp = v),
        );
    }
  }

  Widget _buildSessionForm() {
    switch (_protocol) {
      case SessionProtocol.shell:
        return _buildShellSessionForm();
      case SessionProtocol.ssh:
        return _buildSshSessionForm();
      case SessionProtocol.telnet:
        return _buildTelnetSessionForm();
      case SessionProtocol.tcp:
        return _buildTcpSessionForm();
      case SessionProtocol.serial:
        return _buildSerialSessionForm();
    }
  }

  Widget _buildShellSessionForm() {
    final currentProgram = _shellProgramCtrl.text.trim();
    final selectedPreset =
        _shellPresets.contains(currentProgram) ? currentProgram : 'Custom';

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(22, 18, 22, 18),
      child: Column(
        children: [
          _FormRow(
            label: 'Shell:',
            child: _CompactDropdown(
              value: selectedPreset,
              items: [..._shellPresets, 'Custom'],
              onChanged: (v) {
                setState(() {
                  if (v != 'Custom') {
                    _shellProgramCtrl.text = v;
                  }
                });
              },
            ),
          ),
          if (selectedPreset == 'Custom') ...[
            const SizedBox(height: 10),
            _FormRow(
              label: 'Program:',
              child: _CompactInput(
                controller: _shellProgramCtrl,
                hint: '/path/to/shell',
                onChanged: (_) => setState(() {}),
              ),
            ),
          ],
          const SizedBox(height: 10),
          _buildLabelRow(),
          const SizedBox(height: 10),
          _buildGroupRow(),
          const SizedBox(height: 10),
          _buildTermRow(),
          const SizedBox(height: 10),
          _buildCharsetRow(),
          const SizedBox(height: 10),
          _buildDescriptionRow(),
        ],
      ),
    );
  }

  Widget _buildSshSessionForm() {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(22, 18, 22, 18),
      child: Column(
        children: [
          _FormRow(
            label: 'Host:',
            child: _CompactInput(
              controller: _hostCtrl,
              hint: '[user@]hostname',
              onChanged: (_) => setState(() {}),
            ),
          ),
          const SizedBox(height: 10),
          _FormRow(
            label: 'Port:',
            child: _PortStepperInput(
              controller: _portCtrl,
              onIncrement: () => _stepPort(1),
              onDecrement: () => _stepPort(-1),
            ),
          ),
          const SizedBox(height: 10),
          _buildOneKeyRow(),
          const SizedBox(height: 10),
          _buildLabelRow(),
          const SizedBox(height: 10),
          _buildGroupRow(),
          const SizedBox(height: 10),
          _buildTermRow(),
          const SizedBox(height: 10),
          _buildCharsetRow(),
          const SizedBox(height: 10),
          _buildDescriptionRow(),
          const SizedBox(height: 12),
          _FormRow(
            label: 'Sftp:',
            child: Align(
              alignment: Alignment.centerLeft,
              child: Transform.scale(
                scale: 0.78,
                alignment: Alignment.centerLeft,
                child: Switch(
                  value: _enableSftp,
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  activeThumbColor: Colors.white,
                  activeTrackColor: const Color(0xFF38BDF8),
                  onChanged: (v) => setState(() => _enableSftp = v),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTelnetSessionForm() {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(22, 18, 22, 18),
      child: Column(
        children: [
          _FormRow(
            label: 'Host:',
            child: _CompactInput(
              controller: _hostCtrl,
              hint: '[user@]hostname',
              onChanged: (_) => setState(() {}),
            ),
          ),
          const SizedBox(height: 10),
          _FormRow(
            label: 'Port:',
            child: _PortStepperInput(
              controller: _portCtrl,
              onIncrement: () => _stepPort(1),
              onDecrement: () => _stepPort(-1),
            ),
          ),
          const SizedBox(height: 10),
          _buildOneKeyRow(),
          const SizedBox(height: 10),
          _buildLabelRow(),
          const SizedBox(height: 10),
          _buildGroupRow(),
          const SizedBox(height: 10),
          _buildTermRow(),
          const SizedBox(height: 10),
          _buildCharsetRow(),
          const SizedBox(height: 10),
          _buildDescriptionRow(),
        ],
      ),
    );
  }

  Widget _buildTcpSessionForm() {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(22, 18, 22, 18),
      child: Column(
        children: [
          _FormRow(
            label: 'Host:',
            child: _CompactInput(
              controller: _hostCtrl,
              hint: 'hostname or IP',
              onChanged: (_) => setState(() {}),
            ),
          ),
          const SizedBox(height: 10),
          _FormRow(
            label: 'Port:',
            child: _PortStepperInput(
              controller: _portCtrl,
              onIncrement: () => _stepPort(1),
              onDecrement: () => _stepPort(-1),
            ),
          ),
          const SizedBox(height: 10),
          _FormRow(
            label: 'Data:',
            child: _CompactDropdown(
              value: _dataType,
              items: const ['Text', 'Binary'],
              onChanged: (v) => setState(() => _dataType = v),
            ),
          ),
          const SizedBox(height: 10),
          _buildLabelRow(),
          const SizedBox(height: 10),
          _buildGroupRow(),
          const SizedBox(height: 10),
          _buildCharsetRow(),
          const SizedBox(height: 10),
          _buildDescriptionRow(),
        ],
      ),
    );
  }

  Widget _buildSerialSessionForm() {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(22, 18, 22, 18),
      child: Column(
        children: [
          ..._buildSerialHardwareRows(),
          const SizedBox(height: 10),
          _FormRow(
            label: 'Data:',
            child: _CompactDropdown(
              value: _dataType,
              items: const ['Text', 'Binary'],
              onChanged: (v) => setState(() => _dataType = v),
            ),
          ),
          const SizedBox(height: 10),
          _buildLabelRow(),
          const SizedBox(height: 10),
          _buildGroupRow(),
          const SizedBox(height: 10),
          _buildTermRow(),
          const SizedBox(height: 10),
          _buildCharsetRow(),
          const SizedBox(height: 10),
          _buildDescriptionRow(),
        ],
      ),
    );
  }

  List<Widget> _buildSerialHardwareRows() {
    return [
      _FormRow(
        label: 'Port:',
        child: _CompactInput(
          controller: _serialPortCtrl,
          hint: '/dev/cu.usbserial / COM1',
          onChanged: (_) => setState(() {}),
        ),
      ),
      const SizedBox(height: 10),
      _FormRow(
        label: 'Baud Rate:',
        child: _CompactDropdown(
          value: _baudRateOptions.contains(_baudRate) ? _baudRate : '115200',
          items: _baudRateOptions,
          onChanged: (v) => setState(() => _baudRate = v),
        ),
      ),
      const SizedBox(height: 10),
      _FormRow(
        label: 'Data Bits:',
        child: _CompactDropdown(
          value: _dataBitsOptions.contains(_dataBits) ? _dataBits : '8',
          items: _dataBitsOptions,
          onChanged: (v) => setState(() => _dataBits = v),
        ),
      ),
      const SizedBox(height: 10),
      _FormRow(
        label: 'Parity:',
        child: _CompactDropdown(
          value: _parityOptions.contains(_parity) ? _parity : 'None',
          items: _parityOptions,
          onChanged: (v) => setState(() => _parity = v),
        ),
      ),
      const SizedBox(height: 10),
      _FormRow(
        label: 'Stop Bits:',
        child: _CompactDropdown(
          value: _stopBitsOptions.contains(_stopBits) ? _stopBits : '1',
          items: _stopBitsOptions,
          onChanged: (v) => setState(() => _stopBits = v),
        ),
      ),
      const SizedBox(height: 10),
      _FormRow(
        label: 'Flow Control:',
        child: _CompactDropdown(
          value: _flowControlOptions.contains(_flowControl)
              ? _flowControl
              : 'None',
          items: _flowControlOptions,
          onChanged: (v) => setState(() => _flowControl = v),
        ),
      ),
    ];
  }

  Widget _buildOneKeyRow() {
    final storeOptions = widget.oneKeyStore?.dropdownOptions;
    final options = (storeOptions == null || storeOptions.isEmpty)
        ? const ['None']
        : storeOptions;
    final value = options.contains(_oneKey) ? _oneKey : 'None';
    return _FormRow(
      label: 'OneKey:',
      labelColor: AppColors.statusAmber,
      child: Row(
        children: [
          Expanded(
            child: _CompactDropdown(
              value: value,
              items: options,
              onChanged: (v) => setState(() => _oneKey = v),
            ),
          ),
          if (widget.onManageOneKeys != null) ...[
            const SizedBox(width: 6),
            Tooltip(
              message: 'OneKey Manager',
              child: InkWell(
                onTap: widget.onManageOneKeys,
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
                    Icons.vpn_key_outlined,
                    size: 15,
                    color: AppColors.statusAmber,
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildLabelRow() {
    return _FormRow(
      label: 'Label:',
      child: Row(
        children: [
          Expanded(
            child: _CompactInput(
              controller: _labelCtrl,
              hint: 'Session display name',
            ),
          ),
          const SizedBox(width: 8),
          InkWell(
            onTap: () {
              final idx = _tagColors.indexOf(_labelColor);
              setState(() {
                _labelColor = _tagColors[(idx + 1) % _tagColors.length];
              });
            },
            child: Container(
              width: kSessionFieldHeight,
              height: kSessionFieldHeight,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(5),
                color: const Color(0xFF151221),
                border: Border.all(color: AppColors.borderSubtle),
              ),
              child: Center(
                child: Container(
                  width: 12,
                  height: 12,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(3),
                    color: Color(_labelColor),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildGroupRow() {
    return _FormRow(
      label: 'Group:',
      child: _CompactInput(
        controller: _groupCtrl,
        hint: '[nesting groups] a>b>c',
      ),
    );
  }

  Widget _buildTermRow() {
    return _FormRow(
      label: 'Term:',
      child: _CompactDropdown(
        value: _termOptions.contains(_term) ? _term : 'xterm-256color',
        items: _termOptions,
        onChanged: (v) => setState(() => _term = v),
      ),
    );
  }

  Widget _buildCharsetRow() {
    return _FormRow(
      label: 'Charset:',
      child: _CompactDropdown(
        value: _charsetOptions.contains(_charset) ? _charset : 'UTF-8',
        items: _charsetOptions,
        onChanged: (v) => setState(() => _charset = v),
      ),
    );
  }

  Widget _buildDescriptionRow() {
    return _FormRow(
      label: 'Description:',
      alignTop: true,
      child: TextField(
        controller: _descCtrl,
        maxLines: 4,
        style: TextStyle(
          fontSize: 12,
          fontFamily: 'Menlo',
          color: AppColors.textPrimary,
        ),
        decoration: InputDecoration(
          filled: true,
          fillColor: const Color(0xFF151221),
          contentPadding: const EdgeInsets.all(10),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(5),
            borderSide: BorderSide(color: AppColors.borderSubtle),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(5),
            borderSide: BorderSide(color: AppColors.borderSubtle),
          ),
        ),
      ),
    );
  }

  Widget _buildShellProcessForm() {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(22, 18, 22, 18),
      child: Column(
        children: [
          _FormRow(
            label: 'Program:',
            child: _CompactInput(
              controller: _shellProgramCtrl,
              hint: '/bin/zsh',
              onChanged: (_) => setState(() {}),
            ),
          ),
          const SizedBox(height: 10),
          _FormRow(
            label: 'Arguments:',
            child: _CompactInput(
              controller: _shellArgsCtrl,
              hint: '--login -i',
            ),
          ),
          const SizedBox(height: 10),
          _FormRow(
            label: 'Working Dir:',
            child: _CompactInput(
              controller: _workingDirCtrl,
              hint: '~',
            ),
          ),
          const SizedBox(height: 10),
          _FormRow(
            label: 'Environment:',
            alignTop: true,
            child: TextField(
              controller: _envVarsCtrl,
              maxLines: 3,
              style: TextStyle(
                fontSize: 12,
                fontFamily: 'Menlo',
                color: AppColors.textPrimary,
              ),
              decoration: InputDecoration(
                hintText: 'KEY=VALUE (one per line)',
                hintStyle: TextStyle(fontSize: 12, color: AppColors.textMuted),
                filled: true,
                fillColor: const Color(0xFF151221),
                contentPadding: const EdgeInsets.all(10),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(5),
                  borderSide: BorderSide(color: AppColors.borderSubtle),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(5),
                  borderSide: BorderSide(color: AppColors.borderSubtle),
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
          _FormRow(
            label: 'Auto Exec:',
            child: _CompactInput(
              controller: _startupCmdCtrl,
              hint: 'Execute command after start',
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAuthForm() {
    final methodLabel = switch (_authMethod) {
      AuthMethod.password => 'Password',
      AuthMethod.privateKey => 'Public Key',
      AuthMethod.keyboardInteractive => 'Keyboard-Interactive',
      AuthMethod.agent => 'SSH Agent',
    };

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(22, 18, 22, 18),
      child: Column(
        children: [
          _FormRow(
            label: 'Username:',
            child: _CompactInput(controller: _userCtrl, hint: 'root / ubuntu'),
          ),
          const SizedBox(height: 10),
          _FormRow(
            label: 'Method:',
            child: _CompactDropdown(
              value: methodLabel,
              items: const [
                'Password',
                'Public Key',
                'Keyboard-Interactive',
                'SSH Agent',
              ],
              onChanged: (v) => setState(() {
                _authMethod = switch (v) {
                  'Public Key' => AuthMethod.privateKey,
                  'Keyboard-Interactive' => AuthMethod.keyboardInteractive,
                  'SSH Agent' => AuthMethod.agent,
                  _ => AuthMethod.password,
                };
              }),
            ),
          ),
          const SizedBox(height: 10),
          if (_authMethod == AuthMethod.password)
            _FormRow(
              label: 'Password:',
              child: _CompactInput(
                controller: _passwordCtrl,
                hint: 'Optional (can prompt on connect)',
                obscureText: true,
              ),
            )
          else if (_authMethod == AuthMethod.privateKey)
            _FormRow(
              label: 'Private Key:',
              child: SessionPrivateKeyField(
                controller: _keyPathCtrl,
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildSshConnectionForm() {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(22, 18, 22, 18),
      child: Column(
        children: [
          _FormRow(
            label: 'Keepalive (s):',
            child: _CompactInput(controller: _keepaliveCtrl, hint: '30'),
          ),
          const SizedBox(height: 10),
          _FormRow(
            label: 'Auto Exec:',
            child: _CompactInput(
              controller: _startupCmdCtrl,
              hint: 'Execute command after authentication',
            ),
          ),
          const SizedBox(height: 10),
          _FormRow(
            label: 'Protocol:',
            child: Text(
              'SSH v2',
              style: TextStyle(
                fontSize: 12,
                fontFamily: 'Menlo',
                color: AppColors.textPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTelnetConnectionForm() {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(22, 18, 22, 18),
      child: Column(
        children: [
          _FormRow(
            label: 'Keepalive (s):',
            child: _CompactInput(controller: _keepaliveCtrl, hint: '30'),
          ),
          const SizedBox(height: 10),
          _FormRow(
            label: 'Local Echo:',
            child: Align(
              alignment: Alignment.centerLeft,
              child: Transform.scale(
                scale: 0.78,
                alignment: Alignment.centerLeft,
                child: Switch(
                  value: _localEcho,
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  activeThumbColor: Colors.white,
                  activeTrackColor: AppColors.accentPurple,
                  onChanged: (v) => setState(() => _localEcho = v),
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
          _FormRow(
            label: 'Protocol:',
            child: Text(
              'TELNET',
              style: TextStyle(
                fontSize: 12,
                fontFamily: 'Menlo',
                color: AppColors.textPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTcpConnectionForm() {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(22, 18, 22, 18),
      child: Column(
        children: [
          _FormRow(
            label: 'Keepalive (s):',
            child: _CompactInput(controller: _keepaliveCtrl, hint: '30'),
          ),
          const SizedBox(height: 10),
          _FormRow(
            label: 'Data:',
            child: _CompactDropdown(
              value: _dataType,
              items: const ['Text', 'Binary'],
              onChanged: (v) => setState(() => _dataType = v),
            ),
          ),
          const SizedBox(height: 10),
          _FormRow(
            label: 'Local Echo:',
            child: Align(
              alignment: Alignment.centerLeft,
              child: Transform.scale(
                scale: 0.78,
                alignment: Alignment.centerLeft,
                child: Switch(
                  value: _localEcho,
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  activeThumbColor: Colors.white,
                  activeTrackColor: AppColors.accentPurple,
                  onChanged: (v) => setState(() => _localEcho = v),
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
          _FormRow(
            label: 'Protocol:',
            child: Text(
              'RAW TCP',
              style: TextStyle(
                fontSize: 12,
                fontFamily: 'Menlo',
                color: AppColors.textPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSerialConnectionForm() {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(22, 18, 22, 18),
      child: Column(
        children: [
          ..._buildSerialHardwareRows(),
          const SizedBox(height: 10),
          _FormRow(
            label: 'Data:',
            child: _CompactDropdown(
              value: _dataType,
              items: const ['Text', 'Binary'],
              onChanged: (v) => setState(() => _dataType = v),
            ),
          ),
        ],
      ),
    );
  }
}

class _FormRow extends StatelessWidget {
  final String label;
  final Widget child;
  final Color? labelColor;
  final bool alignTop;

  const _FormRow({
    required this.label,
    required this.child,
    this.labelColor,
    this.alignTop = false,
  });

  @override
  Widget build(BuildContext context) {
    return SessionFormRow(
      label: label,
      labelColor: labelColor,
      alignTop: alignTop,
      labelWidth: 120,
      child: child,
    );
  }
}

class _CompactInput extends StatelessWidget {
  final TextEditingController controller;
  final String hint;
  final bool obscureText;
  final ValueChanged<String>? onChanged;

  const _CompactInput({
    required this.controller,
    required this.hint,
    this.obscureText = false,
    this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return SessionCompactInput(
      controller: controller,
      hint: hint,
      obscureText: obscureText,
      onChanged: onChanged,
    );
  }
}

class _PortStepperInput extends StatefulWidget {
  final TextEditingController controller;
  final VoidCallback onIncrement;
  final VoidCallback onDecrement;

  const _PortStepperInput({
    required this.controller,
    required this.onIncrement,
    required this.onDecrement,
  });

  @override
  State<_PortStepperInput> createState() => _PortStepperInputState();
}

class _PortStepperInputState extends State<_PortStepperInput> {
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
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
              child: TextField(
                controller: widget.controller,
                textAlignVertical: TextAlignVertical.center,
                style: TextStyle(
                  fontSize: 12,
                  height: 1.25,
                  fontFamily: 'Menlo',
                  color: AppColors.textPrimary,
                ),
                decoration: const InputDecoration(
                  isDense: true,
                  isCollapsed: true,
                  border: InputBorder.none,
                  contentPadding:
                      EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                ),
              ),
            ),
            Column(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                InkWell(
                  onTap: widget.onIncrement,
                  child: SizedBox(
                    width: 22,
                    height: 14,
                    child: Icon(
                      Icons.arrow_drop_up_rounded,
                      size: 14,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ),
                InkWell(
                  onTap: widget.onDecrement,
                  child: SizedBox(
                    width: 22,
                    height: 14,
                    child: Icon(
                      Icons.arrow_drop_down_rounded,
                      size: 14,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(width: 2),
          ],
        ),
      ),
    );
  }
}

class _CompactDropdown extends StatelessWidget {
  final String value;
  final List<String> items;
  final ValueChanged<String> onChanged;

  const _CompactDropdown({
    required this.value,
    required this.items,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return SessionCompactDropdown(
      value: value,
      items: items,
      onChanged: onChanged,
    );
  }
}

class _ResizeHandle extends StatelessWidget {
  final double? left;
  final double? right;
  final double? top;
  final double? bottom;
  final double? width;
  final double? height;
  final MouseCursor cursor;
  final ValueChanged<Offset> onDrag;

  const _ResizeHandle({
    this.left,
    this.right,
    this.top,
    this.bottom,
    this.width,
    this.height,
    required this.cursor,
    required this.onDrag,
  });

  @override
  Widget build(BuildContext context) {
    return Positioned(
      left: left,
      right: right,
      top: top,
      bottom: bottom,
      width: width,
      height: height,
      child: MouseRegion(
        cursor: cursor,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onPanUpdate: (d) => onDrag(d.delta),
          child: const SizedBox.expand(),
        ),
      ),
    );
  }
}

class _NativeCornerCursor extends MouseCursor {
  final String position;
  final SystemMouseCursor fallback;

  const _NativeCornerCursor({
    required this.position,
    required this.fallback,
  });

  @override
  MouseCursorSession createSession(int device) {
    return _NativeCornerCursorSession(this, device);
  }

  @override
  String get debugDescription => '_NativeCornerCursor($position)';

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is _NativeCornerCursor &&
          other.position == position &&
          other.fallback == fallback;

  @override
  int get hashCode => Object.hash(position, fallback);
}

class _NativeCornerCursorSession extends MouseCursorSession {
  static const _windowChannel = MethodChannel('sd_ssh_terminal/window');

  _NativeCornerCursorSession(_NativeCornerCursor super.cursor, super.device);

  @override
  _NativeCornerCursor get cursor => super.cursor as _NativeCornerCursor;

  @override
  Future<void> activate() async {
    if (!Platform.isMacOS) {
      await SystemChannels.mouseCursor.invokeMethod<void>(
        'activateSystemCursor',
        <String, dynamic>{
          'device': device,
          'kind': cursor.fallback.kind,
        },
      );
      return;
    }

    try {
      await _windowChannel.invokeMethod<void>(
        'setCornerCursor',
        cursor.position,
      );
    } catch (_) {
      await SystemChannels.mouseCursor.invokeMethod<void>(
        'activateSystemCursor',
        <String, dynamic>{
          'device': device,
          'kind': SystemMouseCursors.precise.kind,
        },
      );
    }
  }

  @override
  void dispose() {}
}
