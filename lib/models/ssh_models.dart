import 'dart:async';

import 'package:xterm/xterm.dart';

enum AuthMethod { password, privateKey, keyboardInteractive, agent }

enum SessionProtocol { shell, ssh, telnet, tcp, serial }

class SshTunnelRule {
  final String type; // Local | Remote | Dynamic
  final int listenPort;
  final String targetHost;
  final int targetPort;

  const SshTunnelRule({
    this.type = 'Local',
    this.listenPort = 8080,
    this.targetHost = '127.0.0.1',
    this.targetPort = 80,
  });

  SshTunnelRule copyWith({
    String? type,
    int? listenPort,
    String? targetHost,
    int? targetPort,
  }) {
    return SshTunnelRule(
      type: type ?? this.type,
      listenPort: listenPort ?? this.listenPort,
      targetHost: targetHost ?? this.targetHost,
      targetPort: targetPort ?? this.targetPort,
    );
  }

  Map<String, dynamic> toJson() => {
        'type': type,
        'listenPort': listenPort,
        'targetHost': targetHost,
        'targetPort': targetPort,
      };

  factory SshTunnelRule.fromJson(Map<String, dynamic> json) {
    return SshTunnelRule(
      type: json['type'] as String? ?? 'Local',
      listenPort: (json['listenPort'] as num?)?.toInt() ?? 8080,
      targetHost: json['targetHost'] as String? ?? '127.0.0.1',
      targetPort: (json['targetPort'] as num?)?.toInt() ?? 80,
    );
  }
}

class SessionAdvancedSettings {
  // Terminal -> Keyboard
  final String backspaceSends;
  final String deleteSends;
  // Terminal -> Logging
  final String logOption;
  final String logFile;
  final String logMode;
  final int logMaxSizeMb;
  // Window
  final int bufferLines;
  final String caretStyle;
  final bool caretBlink;
  // Proxy (SSH / Telnet / Tcp)
  final String proxyType;
  final String proxyHost;
  final int proxyPort;
  final String proxyUsername;
  final String proxyPassword;
  final String proxyCommand;
  // SSH -> Agent
  final bool enableAgent;
  final bool forwardAgent;
  // SSH -> SFTP
  final String sftpDirPermissions;
  final String sftpFilePermissions;
  final bool sftpFixInvalidPath;
  // SSH -> Tunnels
  final List<SshTunnelRule> tunnels;

  const SessionAdvancedSettings({
    this.backspaceSends = 'ASCII DEL (0x7F)',
    this.deleteSends = 'Escape Sequence',
    this.logOption = 'Log nothing',
    this.logFile = '',
    this.logMode = 'Append log file',
    this.logMaxSizeMb = 10,
    this.bufferLines = 10000,
    this.caretStyle = 'Line',
    this.caretBlink = true,
    this.proxyType = 'None',
    this.proxyHost = '',
    this.proxyPort = 1080,
    this.proxyUsername = '',
    this.proxyPassword = '',
    this.proxyCommand = '',
    this.enableAgent = true,
    this.forwardAgent = false,
    this.sftpDirPermissions = '755',
    this.sftpFilePermissions = '644',
    this.sftpFixInvalidPath = true,
    this.tunnels = const [],
  });

  SessionAdvancedSettings copyWith({
    String? backspaceSends,
    String? deleteSends,
    String? logOption,
    String? logFile,
    String? logMode,
    int? logMaxSizeMb,
    int? bufferLines,
    String? caretStyle,
    bool? caretBlink,
    String? proxyType,
    String? proxyHost,
    int? proxyPort,
    String? proxyUsername,
    String? proxyPassword,
    String? proxyCommand,
    bool? enableAgent,
    bool? forwardAgent,
    String? sftpDirPermissions,
    String? sftpFilePermissions,
    bool? sftpFixInvalidPath,
    List<SshTunnelRule>? tunnels,
  }) {
    return SessionAdvancedSettings(
      backspaceSends: backspaceSends ?? this.backspaceSends,
      deleteSends: deleteSends ?? this.deleteSends,
      logOption: logOption ?? this.logOption,
      logFile: logFile ?? this.logFile,
      logMode: logMode ?? this.logMode,
      logMaxSizeMb: logMaxSizeMb ?? this.logMaxSizeMb,
      bufferLines: bufferLines ?? this.bufferLines,
      caretStyle: caretStyle ?? this.caretStyle,
      caretBlink: caretBlink ?? this.caretBlink,
      proxyType: proxyType ?? this.proxyType,
      proxyHost: proxyHost ?? this.proxyHost,
      proxyPort: proxyPort ?? this.proxyPort,
      proxyUsername: proxyUsername ?? this.proxyUsername,
      proxyPassword: proxyPassword ?? this.proxyPassword,
      proxyCommand: proxyCommand ?? this.proxyCommand,
      enableAgent: enableAgent ?? this.enableAgent,
      forwardAgent: forwardAgent ?? this.forwardAgent,
      sftpDirPermissions: sftpDirPermissions ?? this.sftpDirPermissions,
      sftpFilePermissions: sftpFilePermissions ?? this.sftpFilePermissions,
      sftpFixInvalidPath: sftpFixInvalidPath ?? this.sftpFixInvalidPath,
      tunnels: tunnels ?? this.tunnels,
    );
  }

  Map<String, dynamic> toJson() => {
        'backspaceSends': backspaceSends,
        'deleteSends': deleteSends,
        'logOption': logOption,
        'logFile': logFile,
        'logMode': logMode,
        'logMaxSizeMb': logMaxSizeMb,
        'bufferLines': bufferLines,
        'caretStyle': caretStyle,
        'caretBlink': caretBlink,
        'proxyType': proxyType,
        'proxyHost': proxyHost,
        'proxyPort': proxyPort,
        'proxyUsername': proxyUsername,
        'proxyPassword': proxyPassword,
        'proxyCommand': proxyCommand,
        'enableAgent': enableAgent,
        'forwardAgent': forwardAgent,
        'sftpDirPermissions': sftpDirPermissions,
        'sftpFilePermissions': sftpFilePermissions,
        'sftpFixInvalidPath': sftpFixInvalidPath,
        'tunnels': tunnels.map((t) => t.toJson()).toList(),
      };

  factory SessionAdvancedSettings.fromJson(Map<String, dynamic> json) {
    final rawTunnels = json['tunnels'] as List<dynamic>? ?? const [];
    return SessionAdvancedSettings(
      backspaceSends: json['backspaceSends'] as String? ?? 'ASCII DEL (0x7F)',
      deleteSends: json['deleteSends'] as String? ?? 'Escape Sequence',
      logOption: json['logOption'] as String? ?? 'Log nothing',
      logFile: json['logFile'] as String? ?? '',
      logMode: json['logMode'] as String? ?? 'Append log file',
      logMaxSizeMb: (json['logMaxSizeMb'] as num?)?.toInt() ?? 10,
      bufferLines: (json['bufferLines'] as num?)?.toInt() ?? 10000,
      caretStyle: json['caretStyle'] as String? ?? 'Line',
      caretBlink: json['caretBlink'] as bool? ?? true,
      proxyType: json['proxyType'] as String? ?? 'None',
      proxyHost: json['proxyHost'] as String? ?? '',
      proxyPort: (json['proxyPort'] as num?)?.toInt() ?? 1080,
      proxyUsername: json['proxyUsername'] as String? ?? '',
      proxyPassword: json['proxyPassword'] as String? ?? '',
      proxyCommand: json['proxyCommand'] as String? ?? '',
      enableAgent: json['enableAgent'] as bool? ?? true,
      forwardAgent: json['forwardAgent'] as bool? ?? false,
      sftpDirPermissions: json['sftpDirPermissions'] as String? ?? '755',
      sftpFilePermissions: json['sftpFilePermissions'] as String? ?? '644',
      sftpFixInvalidPath: json['sftpFixInvalidPath'] as bool? ?? true,
      tunnels: rawTunnels
          .whereType<Map<String, dynamic>>()
          .map(SshTunnelRule.fromJson)
          .toList(),
    );
  }
}

class SavedHost {
  final String id;
  final String name;
  final String host;
  final int port;
  final String username;
  final AuthMethod authMethod;
  final String? keyPath;
  final String? password;
  final SessionProtocol protocol;
  final String group;
  final String term;
  final String charset;
  final String description;
  final bool enableSftp;
  final int? labelColor;
  final int keepaliveSeconds;
  final String oneKey;
  final String dataType;
  final bool localEcho;
  final String startupCommand;
  final String shellProgram;
  final String shellArguments;
  final String workingDirectory;
  final String environmentVariables;
  final String serialPort;
  final int baudRate;
  final int dataBits;
  final String parity;
  final String stopBits;
  final String flowControl;
  final SessionAdvancedSettings advanced;

  const SavedHost({
    required this.id,
    required this.name,
    required this.host,
    this.port = 22,
    required this.username,
    this.authMethod = AuthMethod.password,
    this.keyPath,
    this.password,
    this.protocol = SessionProtocol.ssh,
    this.group = '',
    this.term = 'xterm-256color',
    this.charset = 'UTF-8',
    this.description = '',
    this.enableSftp = true,
    this.labelColor,
    this.keepaliveSeconds = 30,
    this.oneKey = 'None',
    this.dataType = 'Text',
    this.localEcho = false,
    this.startupCommand = '',
    this.shellProgram = '/bin/zsh',
    this.shellArguments = '',
    this.workingDirectory = '~',
    this.environmentVariables = '',
    this.serialPort = '/dev/cu.usbserial',
    this.baudRate = 115200,
    this.dataBits = 8,
    this.parity = 'None',
    this.stopBits = '1',
    this.flowControl = 'None',
    this.advanced = const SessionAdvancedSettings(),
  });

  String get connectionSummary {
    switch (protocol) {
      case SessionProtocol.shell:
        final args = shellArguments.trim();
        return args.isEmpty ? shellProgram : '$shellProgram $args';
      case SessionProtocol.ssh:
        return '$username@$host:$port';
      case SessionProtocol.telnet:
        final prefix = username.isNotEmpty ? '$username@' : '';
        return 'telnet://$prefix$host:$port';
      case SessionProtocol.tcp:
        return 'tcp://$host:$port ($dataType)';
      case SessionProtocol.serial:
        final p = parity.isNotEmpty ? parity[0] : 'N';
        return '$serialPort ($baudRate $dataBits$p$stopBits)';
    }
  }

  SavedHost copyWith({
    String? id,
    String? name,
    String? host,
    int? port,
    String? username,
    AuthMethod? authMethod,
    String? keyPath,
    String? password,
    SessionProtocol? protocol,
    String? group,
    String? term,
    String? charset,
    String? description,
    bool? enableSftp,
    int? labelColor,
    int? keepaliveSeconds,
    String? oneKey,
    String? dataType,
    bool? localEcho,
    String? startupCommand,
    String? shellProgram,
    String? shellArguments,
    String? workingDirectory,
    String? environmentVariables,
    String? serialPort,
    int? baudRate,
    int? dataBits,
    String? parity,
    String? stopBits,
    String? flowControl,
    SessionAdvancedSettings? advanced,
  }) {
    return SavedHost(
      id: id ?? this.id,
      name: name ?? this.name,
      host: host ?? this.host,
      port: port ?? this.port,
      username: username ?? this.username,
      authMethod: authMethod ?? this.authMethod,
      keyPath: keyPath ?? this.keyPath,
      password: password ?? this.password,
      protocol: protocol ?? this.protocol,
      group: group ?? this.group,
      term: term ?? this.term,
      charset: charset ?? this.charset,
      description: description ?? this.description,
      enableSftp: enableSftp ?? this.enableSftp,
      labelColor: labelColor ?? this.labelColor,
      keepaliveSeconds: keepaliveSeconds ?? this.keepaliveSeconds,
      oneKey: oneKey ?? this.oneKey,
      dataType: dataType ?? this.dataType,
      localEcho: localEcho ?? this.localEcho,
      startupCommand: startupCommand ?? this.startupCommand,
      shellProgram: shellProgram ?? this.shellProgram,
      shellArguments: shellArguments ?? this.shellArguments,
      workingDirectory: workingDirectory ?? this.workingDirectory,
      environmentVariables: environmentVariables ?? this.environmentVariables,
      serialPort: serialPort ?? this.serialPort,
      baudRate: baudRate ?? this.baudRate,
      dataBits: dataBits ?? this.dataBits,
      parity: parity ?? this.parity,
      stopBits: stopBits ?? this.stopBits,
      flowControl: flowControl ?? this.flowControl,
      advanced: advanced ?? this.advanced,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'host': host,
        'port': port,
        'username': username,
        'authMethod': authMethod.name,
        'keyPath': keyPath,
        'password': password,
        'protocol': protocol.name,
        'group': group,
        'term': term,
        'charset': charset,
        'description': description,
        'enableSftp': enableSftp,
        'labelColor': labelColor,
        'keepaliveSeconds': keepaliveSeconds,
        'oneKey': oneKey,
        'dataType': dataType,
        'localEcho': localEcho,
        'startupCommand': startupCommand,
        'shellProgram': shellProgram,
        'shellArguments': shellArguments,
        'workingDirectory': workingDirectory,
        'environmentVariables': environmentVariables,
        'serialPort': serialPort,
        'baudRate': baudRate,
        'dataBits': dataBits,
        'parity': parity,
        'stopBits': stopBits,
        'flowControl': flowControl,
        'advanced': advanced.toJson(),
      };

  factory SavedHost.fromJson(Map<String, dynamic> json) {
    final authName = json['authMethod'] as String? ?? 'password';
    final protoName = json['protocol'] as String? ?? 'ssh';
    final advMap = json['advanced'];
    return SavedHost(
      id: json['id'] as String? ?? '',
      name: json['name'] as String? ?? '',
      host: json['host'] as String? ?? '',
      port: (json['port'] as num?)?.toInt() ?? 22,
      username: json['username'] as String? ?? '',
      authMethod: AuthMethod.values.firstWhere(
        (e) => e.name == authName,
        orElse: () => AuthMethod.password,
      ),
      keyPath: json['keyPath'] as String?,
      password: json['password'] as String?,
      protocol: SessionProtocol.values.firstWhere(
        (e) => e.name == protoName,
        orElse: () => SessionProtocol.ssh,
      ),
      group: json['group'] as String? ?? '',
      term: json['term'] as String? ?? 'xterm-256color',
      charset: json['charset'] as String? ?? 'UTF-8',
      description: json['description'] as String? ?? '',
      enableSftp: json['enableSftp'] as bool? ?? true,
      labelColor: (json['labelColor'] as num?)?.toInt(),
      keepaliveSeconds: (json['keepaliveSeconds'] as num?)?.toInt() ?? 30,
      oneKey: json['oneKey'] as String? ?? 'None',
      dataType: json['dataType'] as String? ?? 'Text',
      localEcho: json['localEcho'] as bool? ?? false,
      startupCommand: json['startupCommand'] as String? ?? '',
      shellProgram: json['shellProgram'] as String? ?? '/bin/zsh',
      shellArguments: json['shellArguments'] as String? ?? '',
      workingDirectory: json['workingDirectory'] as String? ?? '~',
      environmentVariables: json['environmentVariables'] as String? ?? '',
      serialPort: json['serialPort'] as String? ?? '/dev/cu.usbserial',
      baudRate: (json['baudRate'] as num?)?.toInt() ?? 115200,
      dataBits: (json['dataBits'] as num?)?.toInt() ?? 8,
      parity: json['parity'] as String? ?? 'None',
      stopBits: json['stopBits'] as String? ?? '1',
      flowControl: json['flowControl'] as String? ?? 'None',
      advanced: advMap is Map<String, dynamic>
          ? SessionAdvancedSettings.fromJson(advMap)
          : const SessionAdvancedSettings(),
    );
  }
}

class FileEntry {
  final String name;
  final String fullPath;
  final bool isDirectory;
  final int sizeBytes;
  final DateTime modified;
  final String permissions;

  const FileEntry({
    required this.name,
    required this.fullPath,
    required this.isDirectory,
    required this.sizeBytes,
    required this.modified,
    this.permissions = 'rw-r--r--',
  });

  String get formattedSize {
    if (isDirectory) return '--';
    if (sizeBytes < 1024) return '$sizeBytes B';
    if (sizeBytes < 1024 * 1024) {
      return '${(sizeBytes / 1024).toStringAsFixed(1)} KB';
    }
    if (sizeBytes < 1024 * 1024 * 1024) {
      return '${(sizeBytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    }
    return '${(sizeBytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
  }

  String get typeLabel {
    if (isDirectory) return 'Directory';
    final dot = name.lastIndexOf('.');
    if (dot == -1 || dot == name.length - 1) return 'File';
    return '${name.substring(dot + 1).toUpperCase()} File';
  }
}

enum TransferDirection { upload, download }

enum TransferStatus { running, completed, failed }

class TransferItem {
  final String id;
  final String fileName;
  final String sourcePath;
  final String targetPath;
  final TransferDirection direction;
  final int totalBytes;
  double progress;
  TransferStatus status;

  TransferItem({
    required this.id,
    required this.fileName,
    required this.sourcePath,
    required this.targetPath,
    required this.direction,
    required this.totalBytes,
    this.progress = 0.0,
    this.status = TransferStatus.running,
  });
}

class ServerSession {
  final String id;
  final SavedHost host;
  bool isConnected;
  String localPath;
  String remotePath;
  String? remoteHomePath;
  final Terminal terminal;
  List<FileEntry> remoteFiles;
  final List<TransferItem> transfers;
  StreamSubscription<dynamic>? eventSubscription;
  StreamController<List<int>>? outputDecoderController;
  void Function()? onDispose;

  ServerSession({
    required this.id,
    required this.host,
    this.isConnected = true,
    required this.localPath,
    required this.remotePath,
    required this.terminal,
    this.remoteFiles = const [],
    List<TransferItem>? transfers,
    this.eventSubscription,
    this.outputDecoderController,
    this.onDispose,
  }) : transfers = transfers ?? [];

  void dispose() {
    eventSubscription?.cancel();
    eventSubscription = null;
    outputDecoderController?.close();
    outputDecoderController = null;
    onDispose?.call();
  }
}
