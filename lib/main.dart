import 'dart:async';
import 'dart:convert';
import 'dart:io' show Platform;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sd_ssh_terminal/l10n/app_l10n.dart';
import 'package:sd_ssh_terminal/models/app_settings.dart';
import 'package:sd_ssh_terminal/models/onekey_models.dart';
import 'package:sd_ssh_terminal/models/ssh_models.dart';
import 'package:sd_ssh_terminal/services/local_fs_service.dart';
import 'package:sd_ssh_terminal/services/onekey_store.dart';
import 'package:sd_ssh_terminal/services/remote_edit_service.dart';
import 'package:sd_ssh_terminal/src/rust/api/terminal.dart';
import 'package:sd_ssh_terminal/src/rust/api/vault.dart';
import 'package:sd_ssh_terminal/src/rust/frb_generated.dart';
import 'package:sd_ssh_terminal/theme/app_theme.dart';
import 'package:sd_ssh_terminal/widgets/bottom_dock.dart';
import 'package:sd_ssh_terminal/widgets/file_pane.dart';
import 'package:sd_ssh_terminal/widgets/hosts_sidebar.dart';
import 'package:sd_ssh_terminal/widgets/remote_properties_dialog.dart';
import 'package:sd_ssh_terminal/widgets/settings_dialog.dart';
import 'package:sd_ssh_terminal/widgets/system_monitor_panel.dart';
import 'package:sd_ssh_terminal/widgets/vault_lock_screen.dart';
import 'package:xterm/xterm.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  AppL10n.loadSavedLanguage();
  AppColors.loadSavedTheme();
  await RustLib.init();
  runApp(const SshTerminalApp());
}

class SshTerminalApp extends StatelessWidget {
  const SshTerminalApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<String>(
      valueListenable: AppL10n.notifier,
      builder: (context, _, _) {
        return MaterialApp(
          title: 'SD SSH Terminal & File Browser',
          debugShowCheckedModeBanner: false,
          theme: ThemeData(
            brightness: Brightness.dark,
            fontFamily: Platform.isMacOS ? '.AppleSystemUIFont' : null,
            scaffoldBackgroundColor: Colors.transparent,
          ),
          home: const WorkspaceShell(),
        );
      },
    );
  }
}

class WorkspaceShell extends StatefulWidget {
  const WorkspaceShell({super.key});

  @override
  State<WorkspaceShell> createState() => _WorkspaceShellState();
}

class _WorkspaceShellState extends State<WorkspaceShell> {
  static const _windowChannel = MethodChannel('sd_ssh_terminal/window');

  final OneKeyStore _oneKeyStore = OneKeyStore();
  final RemoteEditService _remoteEditService = RemoteEditService();

  final List<SavedHost> _savedHosts = [];

  bool _vaultLoading = true;
  bool _vaultInitialized = false;
  bool _vaultUnlocked = false;
  bool _vaultHasRecoveryKey = false;
  String _vaultDbPath = '';
  AppSettings _appSettings = const AppSettings();
  Timer? _idleLockTimer;

  final List<ServerSession> _sessions = [];
  int _activeSessionIndex = -1;
  ServerSession? _localTerminalSession;

  bool _showSidebar = true;
  bool _showMonitorPanel = true;
  double _monitorPanelWidth = 310.0;
  bool _isDockCollapsed = false;
  double _dockHeight = 230;
  double _splitRatio = 0.5;
  BottomDockTab _dockTab = BottomDockTab.localTerminal;

  late String _localPath;
  late List<FileEntry> _localEntries;

  @override
  void initState() {
    super.initState();
    _oneKeyStore.addListener(_onOneKeyStoreChanged);
    _localPath = LocalFsService.homeDirectory;
    _localEntries = LocalFsService.listDirectory(_localPath);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _checkVaultStatus();
    });
  }

  Future<void> _checkVaultStatus() async {
    final status = await vaultStatus();
    if (!mounted) return;
    if (status.isUnlocked) {
      _vaultInitialized = status.isInitialized;
      _vaultHasRecoveryKey = status.hasRecoveryKey;
      _vaultDbPath = status.dbPath;
      await _onVaultUnlocked();
      return;
    }
    setState(() {
      _vaultLoading = false;
      _vaultInitialized = status.isInitialized;
      _vaultHasRecoveryKey = status.hasRecoveryKey;
      _vaultUnlocked = false;
      _vaultDbPath = status.dbPath;
    });
  }

  Future<void> _onVaultUnlocked() async {
    final hostRecords = await vaultListRecords(kind: 'host');
    final oneKeyRecords = await vaultListRecords(kind: 'onekey');
    final settingRecords = await vaultListRecords(kind: 'setting');

    final hosts = <SavedHost>[];
    for (final rec in hostRecords) {
      try {
        final map = jsonDecode(rec.json);
        if (map is Map<String, dynamic>) {
          hosts.add(SavedHost.fromJson(map));
        }
      } catch (_) {}
    }

    final profiles = <OneKeyProfile>[];
    for (final rec in oneKeyRecords) {
      try {
        final map = jsonDecode(rec.json);
        if (map is Map<String, dynamic>) {
          profiles.add(OneKeyProfile.fromJson(map));
        }
      } catch (_) {}
    }

    var enableAutofill = true;
    var loadedSettings = const AppSettings();
    for (final rec in settingRecords) {
      if (rec.id == 'onekey_autofill') {
        try {
          final map = jsonDecode(rec.json);
          if (map is Map<String, dynamic>) {
            enableAutofill = map['enabled'] as bool? ?? true;
          }
        } catch (_) {}
      } else if (rec.id == 'app_settings') {
        try {
          final map = jsonDecode(rec.json);
          if (map is Map<String, dynamic>) {
            loadedSettings = AppSettings.fromJson(map);
          }
        } catch (_) {}
      }
    }

    _oneKeyStore.onUpsert = (profile) {
      unawaited(
        vaultUpsertRecord(
          kind: 'onekey',
          id: profile.id,
          json: jsonEncode(profile.toJson()),
        ),
      );
    };
    _oneKeyStore.onRemove = (id) {
      unawaited(vaultDeleteRecord(kind: 'onekey', id: id));
    };
    _oneKeyStore.onAutofillChanged = (enabled) {
      unawaited(
        vaultUpsertRecord(
          kind: 'setting',
          id: 'onekey_autofill',
          json: jsonEncode({'enabled': enabled}),
        ),
      );
    };
    _oneKeyStore.loadFromVault(profiles, enableAutofill: enableAutofill);

    AppColors.applyTheme(loadedSettings.theme);

    if (!mounted) return;
    setState(() {
      _savedHosts
        ..clear()
        ..addAll(hosts);
      _appSettings = loadedSettings;
      AppL10n.setLanguage(loadedSettings.language);
      _vaultLoading = false;
      _vaultInitialized = true;
      _vaultUnlocked = true;
    });
    _resetIdleLockTimer();

    if (_localTerminalSession == null) {
      _initLocalTerminal();
    }
  }

  void _updateSettings(AppSettings updated) {
    AppColors.applyTheme(updated.theme);
    AppL10n.setLanguage(updated.language);
    setState(() => _appSettings = updated);
    _resetIdleLockTimer();
    unawaited(
      vaultUpsertRecord(
        kind: 'setting',
        id: 'app_settings',
        json: jsonEncode(updated.toJson()),
      ),
    );
  }

  void _resetIdleLockTimer() {
    _idleLockTimer?.cancel();
    if (!_vaultUnlocked || _appSettings.autoLockMinutes <= 0) return;
    _idleLockTimer = Timer(
      Duration(minutes: _appSettings.autoLockMinutes),
      () {
        if (mounted && _vaultUnlocked) {
          unawaited(_lockVault());
        }
      },
    );
  }

  Future<void> _openSettingsDialog() async {
    await showDialog<void>(
      context: context,
      builder: (ctx) => SettingsDialog(
        initialSettings: _appSettings,
        vaultDbPath: _vaultDbPath,
        onChanged: _updateSettings,
        onChangeMasterPassword: () async {
          final changed = await showDialog<bool>(
            context: ctx,
            builder: (_) => const ChangeMasterPasswordDialog(),
          );
          if (changed == true && mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Master Password güncellendi.')),
            );
          }
        },
        onGenerateRecoveryKey: () async {
          final key = await vaultGenerateRecoveryKey();
          if (!mounted) return;
          setState(() => _vaultHasRecoveryKey = true);
          if (!ctx.mounted) return;
          await showDialog<void>(
            context: ctx,
            builder: (_) => RecoveryKeyDialog(recoveryKey: key),
          );
        },
      ),
    );
  }

  Future<void> _lockVault() async {
    _idleLockTimer?.cancel();
    _remoteEditService.disposeAll();
    for (final session in _sessions) {
      session.dispose();
    }
    await vaultLock();
    _oneKeyStore.clearInMemory();
    if (!mounted) return;
    setState(() {
      _sessions.clear();
      _activeSessionIndex = -1;
      _savedHosts.clear();
      _dockTab = BottomDockTab.localTerminal;
      _vaultUnlocked = false;
    });
  }

  @override
  void dispose() {
    _idleLockTimer?.cancel();
    _remoteEditService.disposeAll();
    _localTerminalSession?.dispose();
    for (final session in _sessions) {
      session.dispose();
    }
    _oneKeyStore.removeListener(_onOneKeyStoreChanged);
    super.dispose();
  }

  void _onOneKeyStoreChanged() => setState(() {});

  ServerSession? get _activeSession {
    if (_activeSessionIndex < 0 || _activeSessionIndex >= _sessions.length) {
      return null;
    }
    return _sessions[_activeSessionIndex];
  }

  void _startWindowDrag() {
    _windowChannel.invokeMethod<void>('startDragging');
  }

  void _initLocalTerminal() {
    final configuredShell = _appSettings.localShell.trim();
    final localHost = SavedHost(
      id: 'local-terminal',
      name: 'Local Terminal',
      host: 'localhost',
      port: 0,
      username: Platform.environment['USER'] ?? 'local',
      protocol: SessionProtocol.shell,
      shellProgram: configuredShell.isNotEmpty
          ? configuredShell
          : (Platform.environment['SHELL'] ?? '/bin/zsh'),
      workingDirectory: '~',
    );
    final session = _createSession(localHost);
    setState(() {
      _localTerminalSession = session;
    });
  }

  void _openSession(SavedHost host) {
    final existingIdx = _sessions.indexWhere((s) => s.host.id == host.id);
    if (existingIdx != -1) {
      setState(() {
        _activeSessionIndex = existingIdx;
        _dockTab = BottomDockTab.terminal;
        _isDockCollapsed = false;
      });
      return;
    }

    final session = _createSession(host);
    setState(() {
      _sessions.add(session);
      _activeSessionIndex = _sessions.length - 1;
      _dockTab = BottomDockTab.terminal;
      _isDockCollapsed = false;
    });
  }

  ServerSession _createSession(SavedHost host) {
    final terminal = Terminal(
      maxLines: host.advanced.bufferLines != 10000
          ? host.advanced.bufferLines
          : _appSettings.terminalBufferLines,
    );
    final homeRemote =
        host.username.isNotEmpty ? '/home/${host.username}' : '/';
    final sessionId = DateTime.now().microsecondsSinceEpoch.toString();

    final outputController = StreamController<List<int>>();
    final oneKey =
        host.oneKey != 'None' ? _oneKeyStore.byName(host.oneKey) : null;
    final expectBuffer = StringBuffer();
    final firedExpectIndexes = <int>{};

    outputController.stream
        .transform(const Utf8Decoder(allowMalformed: true))
        .listen((text) {
      terminal.write(text);
      if (oneKey != null &&
          oneKey.type == OneKeyType.expect &&
          oneKey.expectRules.isNotEmpty) {
        expectBuffer.write(text);
        final bufStr = expectBuffer.toString();
        for (var i = 0; i < oneKey.expectRules.length; i++) {
          if (firedExpectIndexes.contains(i)) continue;
          final rule = oneKey.expectRules[i];
          if (rule.expectText.isEmpty) continue;
          final matched = rule.useRegex
              ? RegExp(rule.expectText).hasMatch(bufStr)
              : bufStr.contains(rule.expectText);
          if (matched) {
            firedExpectIndexes.add(i);
            final payload = rule.sendCarriageReturn
                ? '${rule.sendText}\r'
                : rule.sendText;
            try {
              terminalWrite(sessionId: sessionId, data: utf8.encode(payload));
            } catch (_) {}
          }
        }
        if (expectBuffer.length > 4096) {
          final tail = bufStr.substring(bufStr.length - 1024);
          expectBuffer
            ..clear()
            ..write(tail);
        }
      }
    });

    final session = ServerSession(
      id: sessionId,
      host: host,
      isConnected: false,
      localPath: _localPath,
      remotePath: homeRemote,
      terminal: terminal,
      remoteFiles: const [],
      outputDecoderController: outputController,
      onDispose: () {
        try {
          terminalClose(sessionId: sessionId);
        } catch (_) {}
      },
    );

    terminal.onOutput = (data) {
      try {
        terminalWrite(sessionId: sessionId, data: utf8.encode(data));
      } catch (_) {}
    };

    terminal.onResize = (w, h, pw, ph) {
      try {
        terminalResize(sessionId: sessionId, cols: w, rows: h);
      } catch (_) {}
    };

    _startTerminalBackend(session, oneKey);
    return session;
  }

  void _startTerminalBackend(ServerSession session, OneKeyProfile? oneKey) {
    final host = session.host;
    final terminal = session.terminal;

    Stream<TerminalEvent>? eventStream;
    if (host.protocol == SessionProtocol.shell) {
      terminal.write(
        '\x1b[38;5;213mStarting ${host.shellProgram}...\x1b[0m\r\n',
      );
      final args = host.shellArguments
          .split(RegExp(r'\s+'))
          .where((a) => a.isNotEmpty)
          .toList();
      final envPairs = <(String, String)>[];
      for (final line in host.environmentVariables.split('\n')) {
        final idx = line.indexOf('=');
        if (idx > 0) {
          envPairs.add((
            line.substring(0, idx).trim(),
            line.substring(idx + 1).trim(),
          ));
        }
      }
      eventStream = startLocalShell(
        config: LocalShellConfig(
          sessionId: session.id,
          program: host.shellProgram,
          args: args,
          workingDir: host.workingDirectory,
          envVars: envPairs,
          term: host.term,
          cols: terminal.viewWidth > 0 ? terminal.viewWidth : 80,
          rows: terminal.viewHeight > 0 ? terminal.viewHeight : 24,
          startupCommand:
              host.startupCommand.trim().isEmpty ? null : host.startupCommand,
        ),
      );
    } else if (host.protocol == SessionProtocol.ssh) {
      terminal.write(
        '\x1b[38;5;213mConnecting to ${host.connectionSummary}...\x1b[0m\r\n',
      );
      final useSshOneKey = oneKey != null && oneKey.type == OneKeyType.ssh;
      final username = useSshOneKey && oneKey.username.isNotEmpty
          ? oneKey.username
          : host.username;
      final authMethod = useSshOneKey ? oneKey.authMethod : host.authMethod;
      final password =
          (useSshOneKey ? oneKey.password : host.password) ?? '';
      final keyPath = (useSshOneKey ? oneKey.keyPath : host.keyPath) ?? '';

      final SshAuthConfig authConfig;
      switch (authMethod) {
        case AuthMethod.privateKey:
        case AuthMethod.agent:
          authConfig = SshAuthConfig(
            kind: 1,
            password: '',
            keyPath: keyPath.isEmpty ? '~/.ssh/id_ed25519' : keyPath,
            passphrase: password.isEmpty ? null : password,
          );
          break;
        case AuthMethod.keyboardInteractive:
          authConfig = SshAuthConfig(
            kind: 2,
            password: password,
            keyPath: '',
            passphrase: null,
          );
          break;
        case AuthMethod.password:
          authConfig = SshAuthConfig(
            kind: 0,
            password: password,
            keyPath: '',
            passphrase: null,
          );
          break;
      }

      eventStream = startSshSession(
        config: SshConnectConfig(
          sessionId: session.id,
          host: host.host,
          port: host.port,
          username: username,
          auth: authConfig,
          term: host.term,
          cols: terminal.viewWidth > 0 ? terminal.viewWidth : 80,
          rows: terminal.viewHeight > 0 ? terminal.viewHeight : 24,
          keepaliveSecs: BigInt.from(host.keepaliveSeconds),
          startupCommand:
              host.startupCommand.trim().isEmpty ? null : host.startupCommand,
        ),
      );
    } else {
      terminal.write(
        '\x1b[33mProtocol ${host.protocol.name.toUpperCase()} is not yet implemented in Rust backend.\x1b[0m\r\n',
      );
      return;
    }

    session.eventSubscription = eventStream.listen(
      (event) {
        if (!mounted) return;
        switch (event.kind) {
          case 0: // Connected
            setState(() => session.isConnected = true);
            if (host.protocol == SessionProtocol.ssh && host.enableSftp) {
              unawaited(_navigateRemote(session, '.', isInitialHome: true));
            }
            break;
          case 1: // Data
            session.outputDecoderController?.add(event.bytes);
            break;
          case 2: // Error
            terminal.write('\r\n\x1b[31m[Error] ${event.message}\x1b[0m\r\n');
            setState(() => session.isConnected = false);
            break;
          case 3: // Closed
            terminal.write(
              '\r\n\x1b[90m[Disconnected: ${event.message}]\x1b[0m\r\n',
            );
            setState(() => session.isConnected = false);
            break;
        }
      },
      onError: (Object err) {
        if (!mounted) return;
        terminal.write('\r\n\x1b[31m[Stream Error] $err\x1b[0m\r\n');
        setState(() => session.isConnected = false);
      },
      onDone: () {
        if (!mounted) return;
        if (session.isConnected) {
          setState(() => session.isConnected = false);
        }
      },
    );
  }

  void _closeSession(int index) {
    final removed = _sessions[index];
    _remoteEditService.closeSession(removed.id);
    SystemMonitorPanel.evictSession(removed.id);
    removed.dispose();
    setState(() {
      _sessions.removeAt(index);
      if (_sessions.isEmpty) {
        _activeSessionIndex = -1;
        if (_dockTab == BottomDockTab.terminal) {
          _dockTab = BottomDockTab.localTerminal;
        }
      } else if (_activeSessionIndex >= _sessions.length) {
        _activeSessionIndex = _sessions.length - 1;
      }
    });
  }

  void _saveHost(SavedHost host) {
    setState(() {
      final idx = _savedHosts.indexWhere((h) => h.id == host.id);
      if (idx == -1) {
        _savedHosts.add(host);
      } else {
        _savedHosts[idx] = host;
      }
    });
    unawaited(
      vaultUpsertRecord(
        kind: 'host',
        id: host.id,
        json: jsonEncode(host.toJson()),
      ),
    );
  }

  void _deleteHost(String hostId) {
    setState(() {
      _savedHosts.removeWhere((h) => h.id == hostId);
    });
    unawaited(vaultDeleteRecord(kind: 'host', id: hostId));
  }

  void _onOneKeyRemoved(String name) {
    final updates = <String, String>{};
    for (final host in _savedHosts) {
      if (host.oneKey == name) {
        updates[host.id] = 'None';
      }
    }
    if (updates.isNotEmpty) {
      _applyHostOneKeys(updates);
    }
  }

  void _applyHostOneKeys(Map<String, String> updates) {
    setState(() {
      for (var i = 0; i < _savedHosts.length; i++) {
        final oneKey = updates[_savedHosts[i].id];
        if (oneKey == null) continue;
        final updated = _savedHosts[i].copyWith(oneKey: oneKey);
        _savedHosts[i] = updated;
        unawaited(
          vaultUpsertRecord(
            kind: 'host',
            id: updated.id,
            json: jsonEncode(updated.toJson()),
          ),
        );
      }
      for (var i = 0; i < _sessions.length; i++) {
        final oneKey = updates[_sessions[i].host.id];
        if (oneKey == null) continue;
        final session = _sessions[i];
        final host = session.host.copyWith(oneKey: oneKey);
        _sessions[i] = ServerSession(
          id: session.id,
          host: host,
          isConnected: session.isConnected,
          localPath: session.localPath,
          remotePath: session.remotePath,
          terminal: session.terminal,
          remoteFiles: session.remoteFiles,
          transfers: session.transfers,
        );
      }
    });
  }

  void _navigateLocal(String path) {
    setState(() {
      _localPath = path;
      _localEntries = LocalFsService.listDirectory(path);
    });
  }

  Future<void> _navigateRemote(
    ServerSession session,
    String targetPath, {
    bool isInitialHome = false,
  }) async {
    try {
      final listing = await sftpListDir(
        sessionId: session.id,
        path: targetPath,
      );
      if (!mounted) return;
      final entries = listing.entries
          .map(
            (e) => FileEntry(
              name: e.name,
              fullPath: e.fullPath,
              isDirectory: e.isDirectory,
              sizeBytes: e.sizeBytes.toInt(),
              modified: DateTime.fromMillisecondsSinceEpoch(
                e.modifiedEpochSecs.toInt() * 1000,
              ),
              permissions: e.permissions,
            ),
          )
          .toList();
      setState(() {
        session.remotePath = listing.resolvedPath;
        if (isInitialHome) {
          session.remoteHomePath = listing.resolvedPath;
        }
        session.remoteFiles = entries;
      });
    } catch (e) {
      session.terminal.write('\r\n\x1b[33m[SFTP] $e\x1b[0m\r\n');
    }
  }

  Future<void> _enqueueTransfer({
    required ServerSession session,
    required FileEntry entry,
    required TransferDirection direction,
    String? targetDirectory,
  }) async {
    final targetDir = targetDirectory ??
        (direction == TransferDirection.upload
            ? session.remotePath
            : _localPath);
    final baseDir = targetDir.endsWith('/') ? targetDir : '$targetDir/';
    final targetPath = '$baseDir${entry.name}';
    final item = TransferItem(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      fileName: entry.isDirectory ? '${entry.name}/' : entry.name,
      sourcePath: entry.fullPath,
      targetPath: targetPath,
      direction: direction,
      totalBytes: entry.sizeBytes,
      progress: 0.1,
    );

    setState(() {
      session.transfers.insert(0, item);
      _dockTab = BottomDockTab.transfer;
      _isDockCollapsed = false;
    });

    try {
      if (entry.isDirectory) {
        if (direction == TransferDirection.upload) {
          await sftpUploadDir(
            sessionId: session.id,
            localDir: entry.fullPath,
            remoteDir: targetPath,
          );
        } else {
          await sftpDownloadDir(
            sessionId: session.id,
            remoteDir: entry.fullPath,
            localDir: targetPath,
          );
        }
      } else {
        if (direction == TransferDirection.upload) {
          await sftpUploadFile(
            sessionId: session.id,
            localPath: entry.fullPath,
            remotePath: targetPath,
          );
        } else {
          await sftpDownloadFile(
            sessionId: session.id,
            remotePath: entry.fullPath,
            localPath: targetPath,
          );
        }
      }
      if (!mounted) return;
      setState(() {
        item.progress = 1.0;
        item.status = TransferStatus.completed;
      });
      if (direction == TransferDirection.upload) {
        await _navigateRemote(session, session.remotePath);
      } else {
        _navigateLocal(_localPath);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        item.status = TransferStatus.failed;
      });
      session.terminal.write('\r\n\x1b[31m[SFTP Transfer] $e\x1b[0m\r\n');
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_vaultLoading) {
      return Scaffold(
        backgroundColor: AppColors.bgDeep,
        body: const Center(child: CircularProgressIndicator()),
      );
    }

    if (!_vaultUnlocked) {
      return VaultLockScreen(
        isInitialized: _vaultInitialized,
        hasRecoveryKey: _vaultHasRecoveryKey,
        dbPath: _vaultDbPath,
        onUnlocked: _onVaultUnlocked,
        onVaultReset: _checkVaultStatus,
        onStartWindowDrag: _startWindowDrag,
      );
    }

    final activeSession = _activeSession;
    final connectedHostIds = _sessions.map((s) => s.host.id).toSet();

    return Listener(
      onPointerDown: (_) => _resetIdleLockTimer(),
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: Opacity(
          opacity: _appSettings.windowOpacity,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppColors.borderMedium, width: 1),
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: AppColors.windowGradient,
                ),
              ),
          child: Column(
            children: [
              _buildTopSessionBar(),
              Expanded(
                child: Row(
                  children: [
                    if (_showSidebar) ...[
                      HostsSidebar(
                        hosts: _savedHosts,
                        connectedHostIds: connectedHostIds,
                        selectedHostId: activeSession?.host.id,
                        oneKeyStore: _oneKeyStore,
                        onConnectHost: _openSession,
                        onSaveHost: _saveHost,
                        onDeleteHost: _deleteHost,
                        onApplyHostOneKeys: _applyHostOneKeys,
                        onOneKeyRemoved: _onOneKeyRemoved,
                      ),
                      Container(width: 1, color: AppColors.borderSubtle),
                    ],
                    Expanded(
                      child: Column(
                        children: [
                          Expanded(child: _buildDualFileWorkspace(activeSession)),
                          BottomDock(
                            height: _dockHeight,
                            isCollapsed: _isDockCollapsed,
                            activeTab: _dockTab,
                            settings: _appSettings,
                            localSession: _localTerminalSession,
                            session: activeSession,
                            onResizeDelta: (delta) {
                              setState(() {
                                _isDockCollapsed = false;
                                _dockHeight =
                                    (_dockHeight + delta).clamp(120.0, 460.0);
                              });
                            },
                            onSelectTab: (tab) => setState(() {
                              _dockTab = tab;
                              _isDockCollapsed = false;
                            }),
                            onToggleCollapse: () => setState(
                              () => _isDockCollapsed = !_isDockCollapsed,
                            ),
                            onClearCompletedTransfers: () {
                              if (activeSession == null) return;
                              setState(() {
                                activeSession.transfers.removeWhere(
                                  (t) => t.status == TransferStatus.completed,
                                );
                              });
                            },
                          ),
                        ],
                      ),
                    ),
                    if (activeSession != null &&
                        activeSession.host.protocol == SessionProtocol.ssh &&
                        _showMonitorPanel) ...[
                      MouseRegion(
                        cursor: SystemMouseCursors.resizeColumn,
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onHorizontalDragUpdate: (details) {
                            setState(() {
                              _monitorPanelWidth =
                                  (_monitorPanelWidth - details.delta.dx)
                                      .clamp(250.0, 480.0);
                            });
                          },
                          child: Container(
                            width: 5,
                            color: Colors.transparent,
                            child: Center(
                              child: Container(
                                width: 1,
                                color: AppColors.borderSubtle,
                              ),
                            ),
                          ),
                        ),
                      ),
                      SystemMonitorPanel(
                        session: activeSession,
                        width: _monitorPanelWidth,
                        onClose: () =>
                            setState(() => _showMonitorPanel = false),
                      ),
                    ],
                  ],
                ),
              ),
              _buildStatusBar(activeSession),
            ],
          ),
        ),
      ),
        ),
      ),
    );
  }

  Widget _buildTopSessionBar() {
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onPanStart: (_) => _startWindowDrag(),
      child: Container(
        height: 44,
        padding: const EdgeInsets.fromLTRB(78, 6, 12, 6),
        decoration: BoxDecoration(
          color: AppColors.bgHeader.withValues(alpha: 0.92),
          border: Border(bottom: BorderSide(color: AppColors.borderSubtle)),
        ),
        child: Row(
          children: [
            Tooltip(
              message: _showSidebar
                  ? l10n('Hide Servers', 'Sunucuları Gizle')
                  : l10n('Show Servers', 'Sunucuları Göster'),
              child: InkWell(
                borderRadius: BorderRadius.circular(7),
                onTap: () => setState(() => _showSidebar = !_showSidebar),
                child: Container(
                  width: 28,
                  height: 28,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(7),
                    color: Colors.white.withValues(alpha: 0.06),
                  ),
                  child: Icon(
                    Icons.view_sidebar_outlined,
                    size: 15,
                    color: AppColors.textSecondary,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: _sessions.length,
                separatorBuilder: (_, _) => const SizedBox(width: 6),
                itemBuilder: (context, index) {
                  final session = _sessions[index];
                  final isActive = index == _activeSessionIndex;
                  return GestureDetector(
                    onTap: () => setState(() => _activeSessionIndex = index),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(8),
                        color: isActive
                            ? AppColors.accentPurple.withValues(alpha: 0.25)
                            : Colors.white.withValues(alpha: 0.05),
                        border: Border.all(
                          color: isActive
                              ? AppColors.accentPurple.withValues(alpha: 0.6)
                              : AppColors.borderSubtle,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 7,
                            height: 7,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: session.isConnected
                                  ? AppColors.statusGreen
                                  : AppColors.statusAmber,
                            ),
                          ),
                          const SizedBox(width: 7),
                          Text(
                            '${index + 1}. ${session.host.name}',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight:
                                  isActive ? FontWeight.w600 : FontWeight.w400,
                              color: isActive
                                  ? Colors.white
                                  : AppColors.textSecondary,
                            ),
                          ),
                          const SizedBox(width: 8),
                          InkWell(
                            borderRadius: BorderRadius.circular(4),
                            onTap: () => _closeSession(index),
                            child: Icon(
                              Icons.close_rounded,
                              size: 13,
                              color: AppColors.textMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(width: 8),
            Tooltip(
              message: l10n('System Monitor', 'Sistem Monitörü'),
              child: InkWell(
                borderRadius: BorderRadius.circular(7),
                onTap: () =>
                    setState(() => _showMonitorPanel = !_showMonitorPanel),
                child: Container(
                  width: 28,
                  height: 28,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(7),
                    color: _showMonitorPanel
                        ? AppColors.accentPurple.withValues(alpha: 0.25)
                        : Colors.white.withValues(alpha: 0.06),
                    border: _showMonitorPanel
                        ? Border.all(
                            color: AppColors.accentPurple.withValues(alpha: 0.5),
                          )
                        : null,
                  ),
                  child: Icon(
                    Icons.monitor_heart_outlined,
                    size: 15,
                    color: _showMonitorPanel
                        ? AppColors.accentPurple
                        : AppColors.textSecondary,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 6),
            Tooltip(
              message: l10n('Settings', 'Ayarlar'),
              child: InkWell(
                borderRadius: BorderRadius.circular(7),
                onTap: _openSettingsDialog,
                child: Container(
                  width: 28,
                  height: 28,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(7),
                    color: Colors.white.withValues(alpha: 0.06),
                  ),
                  child: Icon(
                    Icons.settings_outlined,
                    size: 15,
                    color: AppColors.textSecondary,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 6),
            PopupMenuButton<String>(
              tooltip: l10n('Vault', 'Kasa'),
              color: AppColors.bgHeader,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
                side: BorderSide(color: AppColors.borderMedium),
              ),
              onSelected: (value) async {
                if (value == 'lock') {
                  await _lockVault();
                } else if (value == 'change_password') {
                  final changed = await showDialog<bool>(
                    context: context,
                    builder: (_) => const ChangeMasterPasswordDialog(),
                  );
                  if (changed == true && mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          l10n(
                            'Master Password updated.',
                            'Master Password güncellendi.',
                          ),
                        ),
                      ),
                    );
                  }
                } else if (value == 'recovery_key') {
                  final key = await vaultGenerateRecoveryKey();
                  if (!mounted) return;
                  setState(() => _vaultHasRecoveryKey = true);
                  await showDialog<void>(
                    context: context,
                    builder: (_) => RecoveryKeyDialog(recoveryKey: key),
                  );
                }
              },
              itemBuilder: (_) => [
                _menuItem(
                  'lock',
                  Icons.lock_outline_rounded,
                  l10n('Lock Vault', 'Kasayı Kilitle'),
                ),
                _menuItem(
                  'change_password',
                  Icons.key_rounded,
                  l10n(
                    'Change Master Password...',
                    'Master Password Değiştir...',
                  ),
                ),
                _menuItem(
                  'recovery_key',
                  Icons.verified_user_outlined,
                  l10n(
                    'Generate Recovery Key...',
                    'Kurtarma Anahtarı Oluştur...',
                  ),
                ),
              ],
              child: Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(7),
                  color: Colors.white.withValues(alpha: 0.06),
                ),
                child: Icon(
                  Icons.lock_outline_rounded,
                  size: 15,
                  color: AppColors.textSecondary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDualFileWorkspace(ServerSession? session) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final totalWidth =
            (constraints.maxWidth - 5).clamp(1.0, double.infinity);
        final leftWidth = totalWidth > 360
            ? (totalWidth * _splitRatio).clamp(180.0, totalWidth - 180.0)
            : totalWidth * 0.5;

        final visibleLocal = _appSettings.showHiddenFiles
            ? _localEntries
            : _localEntries.where((e) => !e.name.startsWith('.')).toList();
        final visibleRemote = session == null
            ? const <FileEntry>[]
            : (_appSettings.showHiddenFiles
                ? session.remoteFiles
                : session.remoteFiles
                    .where((e) => !e.name.startsWith('.'))
                    .toList());

        return Row(
          children: [
            SizedBox(
              width: leftWidth,
              child: FilePane(
                title: 'LOCAL',
                isRemote: false,
                currentPath: _localPath,
                entries: visibleLocal,
                onNavigateUp: () =>
                    _navigateLocal(LocalFsService.parentDirectory(_localPath)),
                onNavigateHome: () =>
                    _navigateLocal(LocalFsService.homeDirectory),
                onRefresh: () => _navigateLocal(_localPath),
                onOpenEntry: (entry) => _navigateLocal(entry.fullPath),
                onTransferEntry: (entry) {
                  if (session == null) return;
                  _enqueueTransfer(
                    session: session,
                    entry: entry,
                    direction: TransferDirection.upload,
                  );
                },
                onReceiveDrop: session == null
                    ? null
                    : (entry, targetDir) {
                        _enqueueTransfer(
                          session: session,
                          entry: entry,
                          direction: TransferDirection.download,
                          targetDirectory: targetDir,
                        );
                      },
              ),
            ),
            MouseRegion(
              cursor: SystemMouseCursors.resizeColumn,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onHorizontalDragUpdate: (details) {
                  if (totalWidth <= 360) return;
                  setState(() {
                    _splitRatio =
                        ((leftWidth + details.delta.dx) / totalWidth)
                            .clamp(0.2, 0.8);
                  });
                },
                child: Container(
                  width: 5,
                  color: Colors.transparent,
                  child: Center(
                    child: Container(
                      width: 1,
                      color: AppColors.borderSubtle,
                    ),
                  ),
                ),
              ),
            ),
            Expanded(
              child: session == null
                  ? Container(
                      color: AppColors.bgPanel,
                      child: Center(
                        child: Text(
                          l10n(
                            'Select a server from the left panel to browse remote files',
                            'Uzak dosyaları görmek için sol panelden bir sunucu seçin',
                          ),
                          style: TextStyle(
                            fontSize: 12.5,
                            color: AppColors.textMuted,
                          ),
                        ),
                      ),
                    )
                  : FilePane(
                      title: 'SERVER',
                      isRemote: true,
                      currentPath: session.remotePath,
                      entries: visibleRemote,
                      onNavigateUp: () {
                        final parts = session.remotePath
                            .split('/')
                            .where((p) => p.isNotEmpty)
                            .toList();
                        if (parts.isEmpty) return;
                        parts.removeLast();
                        _navigateRemote(
                          session,
                          parts.isEmpty ? '/' : '/${parts.join('/')}',
                        );
                      },
                      onNavigateHome: () => _navigateRemote(
                        session,
                        session.remoteHomePath ?? '.',
                      ),
                      onRefresh: () =>
                          _navigateRemote(session, session.remotePath),
                      onOpenEntry: (entry) =>
                          _navigateRemote(session, entry.fullPath),
                      onTransferEntry: (entry) => _enqueueTransfer(
                        session: session,
                        entry: entry,
                        direction: TransferDirection.download,
                      ),
                      onReceiveDrop: (entry, targetDir) => _enqueueTransfer(
                        session: session,
                        entry: entry,
                        direction: TransferDirection.upload,
                        targetDirectory: targetDir,
                      ),
                      onSecondaryTap: (ctx, pos, entry) =>
                          _showRemoteContextMenu(ctx, pos, session, entry),
                    ),
            ),
          ],
        );
      },
    );
  }

  Future<void> _showRemoteContextMenu(
    BuildContext context,
    Offset globalPosition,
    ServerSession session,
    FileEntry? entry,
  ) async {
    final overlay =
        Overlay.of(context).context.findRenderObject() as RenderBox?;
    final size = overlay?.size ?? const Size(1200, 800);
    final position = RelativeRect.fromRect(
      Rect.fromLTWH(globalPosition.dx, globalPosition.dy, 0, 0),
      Offset.zero & size,
    );

    final items = <PopupMenuEntry<String>>[
      _menuItem('refresh', Icons.refresh_rounded, 'Refresh'),
      if (entry != null && entry.isDirectory)
        _menuItem('open', Icons.folder_open_rounded, 'Open'),
      if (entry != null && !entry.isDirectory) ...[
        _menuItem(
          'edit_default',
          Icons.edit_note_rounded,
          'Open With Default Editor',
        ),
        _menuItem('edit_with', Icons.open_in_new_rounded, 'Open With...'),
      ],
      _menuItem('new_folder', Icons.create_new_folder_outlined, 'New Folder...'),
      if (entry != null) ...[
        const PopupMenuDivider(height: 8),
        _menuItem('rename', Icons.drive_file_rename_outline, 'Rename...'),
        _menuItem('move', Icons.drive_file_move_outlined, 'Move To...'),
        _menuItem('remove', Icons.delete_outline_rounded, 'Remove'),
        const PopupMenuDivider(height: 8),
        _menuItem('download', Icons.download_rounded, 'Download'),
      ],
      const PopupMenuDivider(height: 8),
      _menuItem('copy_dir', Icons.copy_outlined, 'Copy Directory Path'),
      _menuItem(
        'copy_dir_term',
        Icons.terminal_rounded,
        'Copy Directory Path to Terminal',
      ),
      if (entry != null) ...[
        _menuItem('copy_name', Icons.content_copy_rounded, 'Copy Name'),
        _menuItem('copy_path', Icons.link_rounded, 'Copy Path'),
        _menuItem(
          'copy_name_term',
          Icons.keyboard_return_rounded,
          'Copy Name to Terminal',
        ),
        _menuItem(
          'copy_path_term',
          Icons.keyboard_return_rounded,
          'Copy Path to Terminal',
        ),
        const PopupMenuDivider(height: 8),
        _menuItem('properties', Icons.tune_rounded, 'Properties / Permissions...'),
      ],
    ];

    final action = await showMenu<String>(
      context: context,
      position: position,
      color: AppColors.bgHeader,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
        side: BorderSide(color: AppColors.borderMedium),
      ),
      items: items,
    );

    if (action == null || !mounted) return;
    await _handleRemoteMenuAction(action, session, entry);
  }

  PopupMenuItem<String> _menuItem(String value, IconData icon, String label) {
    return PopupMenuItem<String>(
      value: value,
      height: 32,
      child: Row(
        children: [
          Icon(icon, size: 15, color: AppColors.textSecondary),
          const SizedBox(width: 10),
          Text(
            label,
            style: TextStyle(fontSize: 12.5, color: AppColors.textPrimary),
          ),
        ],
      ),
    );
  }

  Future<void> _handleRemoteMenuAction(
    String action,
    ServerSession session,
    FileEntry? entry,
  ) async {
    switch (action) {
      case 'refresh':
        await _navigateRemote(session, session.remotePath);
        break;
      case 'open':
        if (entry != null && entry.isDirectory) {
          await _navigateRemote(session, entry.fullPath);
        }
        break;
      case 'edit_default':
        if (entry != null && !entry.isDirectory) {
          await _openRemoteInEditor(session, entry);
        }
        break;
      case 'edit_with':
        if (entry != null && !entry.isDirectory) {
          final editors = RemoteEditService.detectEditors();
          if (!mounted) return;
          final picked = await showDialog<EditorOption>(
            context: context,
            builder: (ctx) => SimpleDialog(
              backgroundColor: AppColors.bgPanel,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
                side: BorderSide(color: AppColors.borderMedium),
              ),
              title: Text(
                'Open With...',
                style: TextStyle(fontSize: 14, color: AppColors.textPrimary),
              ),
              children: editors
                  .map(
                    (ed) => SimpleDialogOption(
                      onPressed: () => Navigator.of(ctx).pop(ed),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Text(
                          ed.label,
                          style: TextStyle(
                            fontSize: 13,
                            color: AppColors.textPrimary,
                          ),
                        ),
                      ),
                    ),
                  )
                  .toList(),
            ),
          );
          if (picked != null && mounted) {
            await _openRemoteInEditor(session, entry, editor: picked);
          }
        }
        break;
      case 'new_folder':
        final name = await _promptInputDialog(
          title: 'New Folder',
          hint: 'Folder name',
        );
        if (name == null || name.trim().isEmpty) return;
        final base = session.remotePath.endsWith('/')
            ? session.remotePath
            : '${session.remotePath}/';
        try {
          await sftpCreateDir(
            sessionId: session.id,
            path: '$base${name.trim()}',
          );
          await _navigateRemote(session, session.remotePath);
        } catch (e) {
          session.terminal.write('\r\n\x1b[31m[SFTP] $e\x1b[0m\r\n');
        }
        break;
      case 'rename':
        if (entry == null) return;
        final newName = await _promptInputDialog(
          title: 'Rename',
          hint: 'New name',
          initialValue: entry.name,
        );
        if (newName == null ||
            newName.trim().isEmpty ||
            newName.trim() == entry.name) {
          return;
        }
        final base = session.remotePath.endsWith('/')
            ? session.remotePath
            : '${session.remotePath}/';
        try {
          await sftpRename(
            sessionId: session.id,
            oldPath: entry.fullPath,
            newPath: '$base${newName.trim()}',
          );
          await _navigateRemote(session, session.remotePath);
        } catch (e) {
          session.terminal.write('\r\n\x1b[31m[SFTP] $e\x1b[0m\r\n');
        }
        break;
      case 'move':
        if (entry == null) return;
        final target = await _promptInputDialog(
          title: 'Move To',
          hint: 'Full destination path',
          initialValue: entry.fullPath,
        );
        if (target == null ||
            target.trim().isEmpty ||
            target.trim() == entry.fullPath) {
          return;
        }
        try {
          await sftpRename(
            sessionId: session.id,
            oldPath: entry.fullPath,
            newPath: target.trim(),
          );
          await _navigateRemote(session, session.remotePath);
        } catch (e) {
          session.terminal.write('\r\n\x1b[31m[SFTP] $e\x1b[0m\r\n');
        }
        break;
      case 'remove':
        if (entry == null) return;
        if (_appSettings.confirmBeforeDelete) {
          final confirmed = await _confirmDialog(
            title: 'Remove ${entry.isDirectory ? 'Folder' : 'File'}',
            message: 'Are you sure you want to delete "${entry.name}"?',
          );
          if (!confirmed) return;
        }
        try {
          await sftpRemove(
            sessionId: session.id,
            path: entry.fullPath,
            isDirectory: entry.isDirectory,
          );
          await _navigateRemote(session, session.remotePath);
        } catch (e) {
          session.terminal.write('\r\n\x1b[31m[SFTP] $e\x1b[0m\r\n');
        }
        break;
      case 'download':
        if (entry != null) {
          await _enqueueTransfer(
            session: session,
            entry: entry,
            direction: TransferDirection.download,
          );
        }
        break;
      case 'copy_dir':
        await Clipboard.setData(ClipboardData(text: session.remotePath));
        break;
      case 'copy_dir_term':
        _sendTextToSessionTerminal(session, session.remotePath);
        break;
      case 'copy_name':
        if (entry != null) {
          await Clipboard.setData(ClipboardData(text: entry.name));
        }
        break;
      case 'copy_path':
        if (entry != null) {
          await Clipboard.setData(ClipboardData(text: entry.fullPath));
        }
        break;
      case 'copy_name_term':
        if (entry != null) {
          _sendTextToSessionTerminal(session, entry.name);
        }
        break;
      case 'copy_path_term':
        if (entry != null) {
          _sendTextToSessionTerminal(session, entry.fullPath);
        }
        break;
      case 'properties':
        if (entry == null) return;
        try {
          final props = await sftpGetProperties(
            sessionId: session.id,
            path: entry.fullPath,
          );
          if (!mounted) return;
          final updated = await showDialog<bool>(
            context: context,
            builder: (_) => RemotePropertiesDialog(
              sessionId: session.id,
              properties: props,
            ),
          );
          if (updated == true) {
            await _navigateRemote(session, session.remotePath);
          }
        } catch (e) {
          session.terminal.write('\r\n\x1b[31m[SFTP] $e\x1b[0m\r\n');
        }
        break;
    }
  }

  Future<void> _openRemoteInEditor(
    ServerSession session,
    FileEntry entry, {
    EditorOption? editor,
  }) async {
    var resolvedEditor = editor;
    if (resolvedEditor == null &&
        _appSettings.defaultEditor != 'System Default') {
      for (final opt in RemoteEditService.detectEditors()) {
        if (opt.label == _appSettings.defaultEditor) {
          resolvedEditor = opt;
          break;
        }
      }
    }
    try {
      await _remoteEditService.openRemoteFile(
        sessionId: session.id,
        remotePath: entry.fullPath,
        fileName: entry.name,
        editor: resolvedEditor,
        onStatus: (message, {bool isError = false}) {
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              duration: const Duration(seconds: 2),
              behavior: SnackBarBehavior.floating,
              backgroundColor: isError ? Colors.redAccent : AppColors.bgHeader,
              content: Text(
                message,
                style: TextStyle(
                  fontSize: 12,
                  color: isError ? Colors.white : AppColors.textPrimary,
                ),
              ),
            ),
          );
        },
        onUploaded: () {
          if (mounted) {
            unawaited(_navigateRemote(session, session.remotePath));
          }
        },
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: Colors.redAccent,
          content: Text(
            l10n('Could not open in editor: $e', 'Editörde açılamadı: $e'),
          ),
        ),
      );
    }
  }

  void _sendTextToSessionTerminal(ServerSession session, String text) {
    try {
      terminalWrite(sessionId: session.id, data: utf8.encode(text));
      setState(() {
        _dockTab = BottomDockTab.terminal;
        _isDockCollapsed = false;
      });
    } catch (_) {}
  }

  Future<String?> _promptInputDialog({
    required String title,
    required String hint,
    String initialValue = '',
  }) async {
    final ctrl = TextEditingController(text: initialValue);
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.bgPanel,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: BorderSide(color: AppColors.borderMedium),
        ),
        title: Text(
          title,
          style: TextStyle(fontSize: 14, color: AppColors.textPrimary),
        ),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          onSubmitted: (v) => Navigator.of(ctx).pop(v),
          style: TextStyle(fontSize: 13, color: AppColors.textPrimary),
          decoration: InputDecoration(
            hintText: hint,
            hintStyle: TextStyle(fontSize: 12, color: AppColors.textMuted),
            filled: true,
            fillColor: Colors.white.withValues(alpha: 0.06),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(7),
              borderSide: BorderSide(color: AppColors.borderSubtle),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(
              l10n('Cancel', 'İptal'),
              style: TextStyle(color: AppColors.textSecondary),
            ),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.accentPurple,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.of(ctx).pop(ctrl.text),
            child: Text(l10n('OK', 'Tamam')),
          ),
        ],
      ),
    );
    ctrl.dispose();
    return result;
  }

  Future<bool> _confirmDialog({
    required String title,
    required String message,
  }) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.bgPanel,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: BorderSide(color: AppColors.borderMedium),
        ),
        title: Text(
          title,
          style: TextStyle(fontSize: 14, color: AppColors.textPrimary),
        ),
        content: Text(
          message,
          style: TextStyle(fontSize: 12.5, color: AppColors.textSecondary),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(
              l10n('Cancel', 'İptal'),
              style: TextStyle(color: AppColors.textSecondary),
            ),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.redAccent,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(l10n('Delete', 'Sil')),
          ),
        ],
      ),
    );
    return result ?? false;
  }

  Widget _buildStatusBar(ServerSession? session) {
    return Container(
      height: 24,
      padding: const EdgeInsets.symmetric(horizontal: 14),
      decoration: BoxDecoration(
        color: AppColors.bgHeader,
        border: Border(top: BorderSide(color: AppColors.borderSubtle)),
      ),
      child: Row(
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: session != null
                  ? AppColors.statusGreen
                  : AppColors.textMuted,
            ),
          ),
          const SizedBox(width: 7),
          Text(
            session != null
                ? l10n(
                    'Connected: ${session.host.connectionSummary}',
                    'Bağlı: ${session.host.connectionSummary}',
                  )
                : l10n('No active session', 'Aktif oturum yok'),
            style: TextStyle(fontSize: 11, color: AppColors.textSecondary),
          ),
          const Spacer(),
          Text(
            l10n(
              '${_sessions.length} active session(s)  •  SD SSH Terminal',
              '${_sessions.length} aktif oturum  •  SD SSH Terminal',
            ),
            style: TextStyle(fontSize: 11, color: AppColors.textMuted),
          ),
        ],
      ),
    );
  }
}
