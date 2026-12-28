import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:sd_ssh_terminal/l10n/app_l10n.dart';
import 'package:sd_ssh_terminal/src/rust/api/terminal.dart';

class EditorOption {
  final String label;
  final String executable;
  final List<String> argsPrefix;

  const EditorOption({
    required this.label,
    required this.executable,
    this.argsPrefix = const [],
  });
}

class _WatchedRemoteFile {
  final String sessionId;
  final String remotePath;
  final String fileName;
  final String localPath;
  final Directory tempDir;
  String lastSignature;
  bool uploading = false;
  Timer? debounceTimer;
  Timer? pollTimer;
  StreamSubscription<FileSystemEvent>? watchSub;

  _WatchedRemoteFile({
    required this.sessionId,
    required this.remotePath,
    required this.fileName,
    required this.localPath,
    required this.tempDir,
    required this.lastSignature,
  });

  void dispose() {
    debounceTimer?.cancel();
    pollTimer?.cancel();
    watchSub?.cancel();
  }
}

class RemoteEditService {
  final Map<String, _WatchedRemoteFile> _watched = {};

  static const _textExtensions = {
    'txt',
    'md',
    'json',
    'yaml',
    'yml',
    'toml',
    'ini',
    'conf',
    'cfg',
    'env',
    'sh',
    'bash',
    'zsh',
    'py',
    'js',
    'ts',
    'dart',
    'rs',
    'go',
    'java',
    'kt',
    'swift',
    'c',
    'cpp',
    'h',
    'hpp',
    'css',
    'scss',
    'html',
    'xml',
    'sql',
    'log',
    'service',
    'nginx',
  };

  static List<EditorOption> detectEditors() {
    final options = <EditorOption>[];
    if (Platform.isMacOS) {
      options.add(
        EditorOption(
          label: l10n(
            'System Default Text Editor',
            'Sistem Varsayılan Metin Editörü',
          ),
          executable: 'open',
          argsPrefix: ['-t'],
        ),
      );
      const macApps = [
        ('Visual Studio Code', '/Applications/Visual Studio Code.app'),
        ('Cursor', '/Applications/Cursor.app'),
        ('Zed', '/Applications/Zed.app'),
        ('Sublime Text', '/Applications/Sublime Text.app'),
        ('TextEdit', '/System/Applications/TextEdit.app'),
      ];
      for (final (name, appPath) in macApps) {
        if (Directory(appPath).existsSync()) {
          options.add(
            EditorOption(
              label: name,
              executable: 'open',
              argsPrefix: ['-a', name],
            ),
          );
        }
      }
    } else if (Platform.isLinux) {
      options.add(
        EditorOption(
          label: l10n(
            'System Default (xdg-open)',
            'Sistem Varsayılanı (xdg-open)',
          ),
          executable: 'xdg-open',
        ),
      );
      for (final cmd in ['code', 'gedit', 'kate', 'mousepad', 'nano']) {
        final res = Process.runSync('which', [cmd]);
        if (res.exitCode == 0) {
          options.add(EditorOption(label: cmd, executable: cmd));
        }
      }
    } else if (Platform.isWindows) {
      options.add(
        EditorOption(
          label: l10n('System Default', 'Sistem Varsayılanı'),
          executable: 'cmd',
          argsPrefix: ['/c', 'start', ''],
        ),
      );
      options.add(
        const EditorOption(label: 'Notepad', executable: 'notepad.exe'),
      );
    }
    return options;
  }

  static String _contentSignature(Uint8List bytes) {
    var hash = 0xcbf29ce484222325;
    for (final b in bytes) {
      hash ^= b;
      hash = (hash * 0x100000001b3) & 0xFFFFFFFFFFFFFFFF;
    }
    return '${bytes.length}:$hash';
  }

  static String _shortHash(String input) {
    var hash = 0x811c9dc5;
    for (final code in input.codeUnits) {
      hash ^= code;
      hash = (hash * 0x01000193) & 0xFFFFFFFF;
    }
    return hash.toRadixString(16).padLeft(8, '0');
  }

  static bool _shouldOpenAsText(String fileName) {
    if (fileName.startsWith('.')) return true;
    final dot = fileName.lastIndexOf('.');
    if (dot == -1 || dot == fileName.length - 1) return true;
    final ext = fileName.substring(dot + 1).toLowerCase();
    return _textExtensions.contains(ext);
  }

  Future<void> openRemoteFile({
    required String sessionId,
    required String remotePath,
    required String fileName,
    EditorOption? editor,
    required void Function(String message, {bool isError}) onStatus,
    required void Function() onUploaded,
  }) async {
    final key = '$sessionId::$remotePath';
    final safeSession = sessionId.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
    final tempDir = Directory(
      '${Directory.systemTemp.path}/sd_ssh_edit/$safeSession/${_shortHash(remotePath)}',
    );
    if (!tempDir.existsSync()) {
      tempDir.createSync(recursive: true);
    }
    final localPath = '${tempDir.path}/$fileName';

    await sftpDownloadFile(
      sessionId: sessionId,
      remotePath: remotePath,
      localPath: localPath,
    );

    final initialBytes = await File(localPath).readAsBytes();
    final initialSig = _contentSignature(initialBytes);

    final existing = _watched[key];
    if (existing != null) {
      existing.lastSignature = initialSig;
    } else {
      final entry = _WatchedRemoteFile(
        sessionId: sessionId,
        remotePath: remotePath,
        fileName: fileName,
        localPath: localPath,
        tempDir: tempDir,
        lastSignature: initialSig,
      );
      _watched[key] = entry;

      void scheduleSync() {
        entry.debounceTimer?.cancel();
        entry.debounceTimer = Timer(
          const Duration(milliseconds: 250),
          () => _syncIfChanged(entry, onStatus: onStatus, onUploaded: onUploaded),
        );
      }

      entry.watchSub = tempDir.watch().listen((event) {
        if (event.path == localPath ||
            event.path.endsWith('/$fileName') ||
            event is FileSystemMoveEvent) {
          scheduleSync();
        }
      });

      entry.pollTimer = Timer.periodic(
        const Duration(milliseconds: 700),
        (_) => scheduleSync(),
      );
    }

    await _launchEditor(localPath, fileName, editor: editor);
    onStatus(
      l10n(
        '$fileName opened in editor — auto-uploads when you save',
        '$fileName editörde açıldı — kaydettiğinizde otomatik yüklenir',
      ),
    );
  }

  Future<void> _launchEditor(
    String localPath,
    String fileName, {
    EditorOption? editor,
  }) async {
    if (editor != null) {
      final res = await Process.run(
        editor.executable,
        [...editor.argsPrefix, localPath],
      );
      if (res.exitCode != 0) {
        throw Exception(
          l10n(
            'Failed to launch editor (${editor.label}): ${res.stderr}',
            'Editör başlatılamadı (${editor.label}): ${res.stderr}',
          ),
        );
      }
      return;
    }

    if (Platform.isMacOS) {
      if (_shouldOpenAsText(fileName)) {
        final res = await Process.run('open', ['-t', localPath]);
        if (res.exitCode != 0) {
          throw Exception(
            l10n(
              'Failed to open default text editor: ${res.stderr}',
              'Varsayılan metin editörü açılamadı: ${res.stderr}',
            ),
          );
        }
      } else {
        final res = await Process.run('open', [localPath]);
        if (res.exitCode != 0) {
          final fallback = await Process.run('open', ['-t', localPath]);
          if (fallback.exitCode != 0) {
            throw Exception(
              l10n(
                'Failed to open editor: ${fallback.stderr}',
                'Editör açılamadı: ${fallback.stderr}',
              ),
            );
          }
        }
      }
    } else if (Platform.isLinux) {
      await Process.run('xdg-open', [localPath]);
    } else if (Platform.isWindows) {
      await Process.run('cmd', ['/c', 'start', '', localPath]);
    }
  }

  Future<void> _syncIfChanged(
    _WatchedRemoteFile entry, {
    required void Function(String message, {bool isError}) onStatus,
    required void Function() onUploaded,
  }) async {
    if (entry.uploading) return;
    final file = File(entry.localPath);
    if (!file.existsSync()) return;

    Uint8List bytes;
    try {
      bytes = await file.readAsBytes();
    } catch (_) {
      return;
    }
    final sig = _contentSignature(bytes);
    if (sig == entry.lastSignature) return;

    entry.uploading = true;
    try {
      await sftpUploadFile(
        sessionId: entry.sessionId,
        localPath: entry.localPath,
        remotePath: entry.remotePath,
      );
      entry.lastSignature = sig;
      onStatus('✓ ${entry.fileName} sunucuya kaydedildi');
      onUploaded();
    } catch (e) {
      onStatus(
        l10n(
          'Upload error (${entry.fileName}): $e',
          'Yükleme hatası (${entry.fileName}): $e',
        ),
        isError: true,
      );
    } finally {
      entry.uploading = false;
    }
  }

  void closeSession(String sessionId) {
    final keysToRemove = _watched.keys
        .where((k) => _watched[k]?.sessionId == sessionId)
        .toList();
    for (final key in keysToRemove) {
      _watched.remove(key)?.dispose();
    }
    final safeSession = sessionId.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
    final sessionDir = Directory(
      '${Directory.systemTemp.path}/sd_ssh_edit/$safeSession',
    );
    if (sessionDir.existsSync()) {
      try {
        sessionDir.deleteSync(recursive: true);
      } catch (_) {}
    }
  }

  void disposeAll() {
    for (final entry in _watched.values) {
      entry.dispose();
    }
    _watched.clear();
    final rootDir = Directory('${Directory.systemTemp.path}/sd_ssh_edit');
    if (rootDir.existsSync()) {
      try {
        rootDir.deleteSync(recursive: true);
      } catch (_) {}
    }
  }
}
