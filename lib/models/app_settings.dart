class AppSettings {
  final String language;
  final String theme;
  final double windowOpacity;
  final String defaultEditor;
  final String localShell;
  final int autoLockMinutes;
  final String terminalFontFamily;
  final double terminalFontSize;
  final int terminalBufferLines;
  final String terminalCursorType;
  final bool showHiddenFiles;
  final bool confirmBeforeDelete;

  const AppSettings({
    this.language = 'en',
    this.theme = 'Midnight Purple',
    this.windowOpacity = 1.0,
    this.defaultEditor = 'System Default',
    this.localShell = '',
    this.autoLockMinutes = 0,
    this.terminalFontFamily = 'Menlo',
    this.terminalFontSize = 13.0,
    this.terminalBufferLines = 10000,
    this.terminalCursorType = 'Block',
    this.showHiddenFiles = true,
    this.confirmBeforeDelete = true,
  });

  AppSettings copyWith({
    String? language,
    String? theme,
    double? windowOpacity,
    String? defaultEditor,
    String? localShell,
    int? autoLockMinutes,
    String? terminalFontFamily,
    double? terminalFontSize,
    int? terminalBufferLines,
    String? terminalCursorType,
    bool? showHiddenFiles,
    bool? confirmBeforeDelete,
  }) {
    return AppSettings(
      language: language ?? this.language,
      theme: theme ?? this.theme,
      windowOpacity: windowOpacity ?? this.windowOpacity,
      defaultEditor: defaultEditor ?? this.defaultEditor,
      localShell: localShell ?? this.localShell,
      autoLockMinutes: autoLockMinutes ?? this.autoLockMinutes,
      terminalFontFamily: terminalFontFamily ?? this.terminalFontFamily,
      terminalFontSize: terminalFontSize ?? this.terminalFontSize,
      terminalBufferLines: terminalBufferLines ?? this.terminalBufferLines,
      terminalCursorType: terminalCursorType ?? this.terminalCursorType,
      showHiddenFiles: showHiddenFiles ?? this.showHiddenFiles,
      confirmBeforeDelete: confirmBeforeDelete ?? this.confirmBeforeDelete,
    );
  }

  Map<String, dynamic> toJson() => {
        'language': language,
        'theme': theme,
        'windowOpacity': windowOpacity,
        'defaultEditor': defaultEditor,
        'localShell': localShell,
        'autoLockMinutes': autoLockMinutes,
        'terminalFontFamily': terminalFontFamily,
        'terminalFontSize': terminalFontSize,
        'terminalBufferLines': terminalBufferLines,
        'terminalCursorType': terminalCursorType,
        'showHiddenFiles': showHiddenFiles,
        'confirmBeforeDelete': confirmBeforeDelete,
      };

  factory AppSettings.fromJson(Map<String, dynamic> json) {
    return AppSettings(
      language: json['language'] as String? ?? 'en',
      theme: json['theme'] as String? ?? 'Midnight Purple',
      windowOpacity:
          ((json['windowOpacity'] as num?)?.toDouble() ?? 1.0).clamp(0.75, 1.0),
      defaultEditor: json['defaultEditor'] as String? ?? 'System Default',
      localShell: json['localShell'] as String? ?? '',
      autoLockMinutes: (json['autoLockMinutes'] as num?)?.toInt() ?? 0,
      terminalFontFamily: json['terminalFontFamily'] as String? ?? 'Menlo',
      terminalFontSize: ((json['terminalFontSize'] as num?)?.toDouble() ?? 13.0)
          .clamp(10.0, 22.0),
      terminalBufferLines:
          (json['terminalBufferLines'] as num?)?.toInt() ?? 10000,
      terminalCursorType: json['terminalCursorType'] as String? ?? 'Block',
      showHiddenFiles: json['showHiddenFiles'] as bool? ?? true,
      confirmBeforeDelete: json['confirmBeforeDelete'] as bool? ?? true,
    );
  }
}
