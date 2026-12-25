import 'package:sd_ssh_terminal/models/ssh_models.dart';

enum OneKeyType { ssh, expect }

class ExpectRule {
  final String expectText;
  final String sendText;
  final bool useRegex;
  final bool sendCarriageReturn;

  const ExpectRule({
    this.expectText = '',
    this.sendText = '',
    this.useRegex = false,
    this.sendCarriageReturn = true,
  });

  ExpectRule copyWith({
    String? expectText,
    String? sendText,
    bool? useRegex,
    bool? sendCarriageReturn,
  }) {
    return ExpectRule(
      expectText: expectText ?? this.expectText,
      sendText: sendText ?? this.sendText,
      useRegex: useRegex ?? this.useRegex,
      sendCarriageReturn: sendCarriageReturn ?? this.sendCarriageReturn,
    );
  }

  Map<String, dynamic> toJson() => {
        'expectText': expectText,
        'sendText': sendText,
        'useRegex': useRegex,
        'sendCarriageReturn': sendCarriageReturn,
      };

  factory ExpectRule.fromJson(Map<String, dynamic> json) {
    return ExpectRule(
      expectText: json['expectText'] as String? ?? '',
      sendText: json['sendText'] as String? ?? '',
      useRegex: json['useRegex'] as bool? ?? false,
      sendCarriageReturn: json['sendCarriageReturn'] as bool? ?? true,
    );
  }
}

class OneKeyProfile {
  final String id;
  final String name;
  final OneKeyType type;
  final String username;
  final AuthMethod authMethod;
  final String password;
  final String keyPath;
  final bool useAgent;
  final List<ExpectRule> expectRules;
  final String description;

  const OneKeyProfile({
    required this.id,
    required this.name,
    required this.type,
    this.username = '',
    this.authMethod = AuthMethod.password,
    this.password = '',
    this.keyPath = '',
    this.useAgent = true,
    this.expectRules = const [],
    this.description = '',
  });

  OneKeyProfile copyWith({
    String? id,
    String? name,
    OneKeyType? type,
    String? username,
    AuthMethod? authMethod,
    String? password,
    String? keyPath,
    bool? useAgent,
    List<ExpectRule>? expectRules,
    String? description,
  }) {
    return OneKeyProfile(
      id: id ?? this.id,
      name: name ?? this.name,
      type: type ?? this.type,
      username: username ?? this.username,
      authMethod: authMethod ?? this.authMethod,
      password: password ?? this.password,
      keyPath: keyPath ?? this.keyPath,
      useAgent: useAgent ?? this.useAgent,
      expectRules: expectRules ?? this.expectRules,
      description: description ?? this.description,
    );
  }

  String get typeLabel =>
      type == OneKeyType.ssh ? 'SSH OneKey' : 'Expect OneKey';

  String get summary {
    return switch (type) {
      OneKeyType.ssh => username.isEmpty
          ? 'SSH · auth ${_authLabel(authMethod)}'
          : 'SSH · $username · ${_authLabel(authMethod)}',
      OneKeyType.expect =>
        'Expect · ${expectRules.isEmpty ? 'no rules' : '${expectRules.length} rule(s)'}',
    };
  }

  static String _authLabel(AuthMethod method) {
    return switch (method) {
      AuthMethod.password => 'password',
      AuthMethod.privateKey => 'public key',
      AuthMethod.keyboardInteractive => 'keyboard-interactive',
      AuthMethod.agent => 'agent',
    };
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'type': type.name,
        'username': username,
        'authMethod': authMethod.name,
        'password': password,
        'keyPath': keyPath,
        'useAgent': useAgent,
        'expectRules': expectRules.map((r) => r.toJson()).toList(),
        'description': description,
      };

  factory OneKeyProfile.fromJson(Map<String, dynamic> json) {
    final typeName = json['type'] as String? ?? 'ssh';
    final authName = json['authMethod'] as String? ?? 'password';
    final rawRules = json['expectRules'] as List<dynamic>? ?? const [];
    return OneKeyProfile(
      id: json['id'] as String? ?? '',
      name: json['name'] as String? ?? '',
      type: OneKeyType.values.firstWhere(
        (e) => e.name == typeName,
        orElse: () => OneKeyType.ssh,
      ),
      username: json['username'] as String? ?? '',
      authMethod: AuthMethod.values.firstWhere(
        (e) => e.name == authName,
        orElse: () => AuthMethod.password,
      ),
      password: json['password'] as String? ?? '',
      keyPath: json['keyPath'] as String? ?? '',
      useAgent: json['useAgent'] as bool? ?? true,
      expectRules: rawRules
          .whereType<Map<String, dynamic>>()
          .map(ExpectRule.fromJson)
          .toList(),
      description: json['description'] as String? ?? '',
    );
  }
}