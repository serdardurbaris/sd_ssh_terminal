import 'dart:io' show Directory, File, Platform;

import 'package:material_ui/material_ui.dart';
import 'package:xterm/xterm.dart';

class AppThemePalette {
  final Color bgDeep;
  final Color bgSidebar;
  final Color bgPanel;
  final Color bgSurface;
  final Color bgHeader;
  final Color accentPurple;
  final Color accentPink;
  final Color statusGreen;
  final Color statusAmber;
  final Color borderSubtle;
  final Color borderMedium;
  final Color textPrimary;
  final Color textSecondary;
  final Color textMuted;
  final List<Color> windowGradient;
  final Color terminalBg;
  final TerminalTheme terminalTheme;

  const AppThemePalette({
    required this.bgDeep,
    required this.bgSidebar,
    required this.bgPanel,
    required this.bgSurface,
    required this.bgHeader,
    required this.accentPurple,
    required this.accentPink,
    required this.statusGreen,
    required this.statusAmber,
    required this.borderSubtle,
    required this.borderMedium,
    required this.textPrimary,
    required this.textSecondary,
    required this.textMuted,
    required this.windowGradient,
    required this.terminalBg,
    required this.terminalTheme,
  });
}

class AppColors {
  static final Map<String, AppThemePalette> palettes = {
    'Midnight Purple': AppThemePalette(
      bgDeep: const Color(0xFF141020),
      bgSidebar: const Color(0xFF1B1530),
      bgPanel: const Color(0xFF181426),
      bgSurface: const Color(0xFF221B38),
      bgHeader: const Color(0xFF1E1733),
      accentPurple: const Color(0xFF9B4DFF),
      accentPink: const Color(0xFFFF5EC4),
      statusGreen: const Color(0xFF34D399),
      statusAmber: const Color(0xFFFBBF24),
      borderSubtle: Colors.white.withValues(alpha: 0.08),
      borderMedium: Colors.white.withValues(alpha: 0.14),
      textPrimary: Colors.white.withValues(alpha: 0.94),
      textSecondary: Colors.white.withValues(alpha: 0.65),
      textMuted: Colors.white.withValues(alpha: 0.42),
      windowGradient: const [
        Color(0xFF1D1533),
        Color(0xFF151024),
        Color(0xFF141020),
      ],
      terminalBg: const Color(0xFF100D1A),
      terminalTheme: _darkTerminalTheme(
        bg: const Color(0xFF100D1A),
        fg: const Color(0xFFEAE6F8),
        cursor: const Color(0xFFFF5EC4),
        selection: const Color(0x559B4DFF),
      ),
    ),
    'Obsidian Black': AppThemePalette(
      bgDeep: const Color(0xFF0B0C10),
      bgSidebar: const Color(0xFF111318),
      bgPanel: const Color(0xFF13151B),
      bgSurface: const Color(0xFF1A1D25),
      bgHeader: const Color(0xFF161820),
      accentPurple: const Color(0xFF38BDF8),
      accentPink: const Color(0xFF22D3EE),
      statusGreen: const Color(0xFF34D399),
      statusAmber: const Color(0xFFFBBF24),
      borderSubtle: Colors.white.withValues(alpha: 0.08),
      borderMedium: Colors.white.withValues(alpha: 0.15),
      textPrimary: const Color(0xFFF1F5F9),
      textSecondary: const Color(0xFF94A3B8),
      textMuted: const Color(0xFF64748B),
      windowGradient: const [
        Color(0xFF14161D),
        Color(0xFF0F1015),
        Color(0xFF0B0C10),
      ],
      terminalBg: const Color(0xFF090A0E),
      terminalTheme: _darkTerminalTheme(
        bg: const Color(0xFF090A0E),
        fg: const Color(0xFFE2E8F0),
        cursor: const Color(0xFF38BDF8),
        selection: const Color(0x5538BDF8),
      ),
    ),
    'Nord Dark': AppThemePalette(
      bgDeep: const Color(0xFF1E222A),
      bgSidebar: const Color(0xFF242933),
      bgPanel: const Color(0xFF282E3A),
      bgSurface: const Color(0xFF323947),
      bgHeader: const Color(0xFF2B313D),
      accentPurple: const Color(0xFF88C0D0),
      accentPink: const Color(0xFF81A1C1),
      statusGreen: const Color(0xFFA3BE8C),
      statusAmber: const Color(0xFFEBCB8B),
      borderSubtle: const Color(0xFF4C566A).withValues(alpha: 0.45),
      borderMedium: const Color(0xFF4C566A).withValues(alpha: 0.75),
      textPrimary: const Color(0xFFECEFF4),
      textSecondary: const Color(0xFFD8DEE9),
      textMuted: const Color(0xFF8C97AB),
      windowGradient: const [
        Color(0xFF2E3440),
        Color(0xFF242933),
        Color(0xFF1E222A),
      ],
      terminalBg: const Color(0xFF20242C),
      terminalTheme: _darkTerminalTheme(
        bg: const Color(0xFF20242C),
        fg: const Color(0xFFECEFF4),
        cursor: const Color(0xFF88C0D0),
        selection: const Color(0x5588C0D0),
      ),
    ),
    'Dracula': AppThemePalette(
      bgDeep: const Color(0xFF191A21),
      bgSidebar: const Color(0xFF21222C),
      bgPanel: const Color(0xFF282A36),
      bgSurface: const Color(0xFF343746),
      bgHeader: const Color(0xFF232530),
      accentPurple: const Color(0xFFBD93F9),
      accentPink: const Color(0xFFFF79C6),
      statusGreen: const Color(0xFF50FA7B),
      statusAmber: const Color(0xFFF1FA8C),
      borderSubtle: const Color(0xFF6272A4).withValues(alpha: 0.35),
      borderMedium: const Color(0xFF6272A4).withValues(alpha: 0.6),
      textPrimary: const Color(0xFFF8F8F2),
      textSecondary: const Color(0xFFCDD3DE),
      textMuted: const Color(0xFF6272A4),
      windowGradient: const [
        Color(0xFF282A36),
        Color(0xFF21222C),
        Color(0xFF191A21),
      ],
      terminalBg: const Color(0xFF1E1F29),
      terminalTheme: _darkTerminalTheme(
        bg: const Color(0xFF1E1F29),
        fg: const Color(0xFFF8F8F2),
        cursor: const Color(0xFFFF79C6),
        selection: const Color(0x55BD93F9),
      ),
    ),
    'Solarized Dark': AppThemePalette(
      bgDeep: const Color(0xFF00212B),
      bgSidebar: const Color(0xFF002B36),
      bgPanel: const Color(0xFF073642),
      bgSurface: const Color(0xFF0B4352),
      bgHeader: const Color(0xFF042D38),
      accentPurple: const Color(0xFF2AA198),
      accentPink: const Color(0xFFCB4B16),
      statusGreen: const Color(0xFF859900),
      statusAmber: const Color(0xFFB58900),
      borderSubtle: const Color(0xFF586E75).withValues(alpha: 0.35),
      borderMedium: const Color(0xFF586E75).withValues(alpha: 0.6),
      textPrimary: const Color(0xFFFDF6E3),
      textSecondary: const Color(0xFF93A1A1),
      textMuted: const Color(0xFF657B83),
      windowGradient: const [
        Color(0xFF073642),
        Color(0xFF002B36),
        Color(0xFF00212B),
      ],
      terminalBg: const Color(0xFF002B36),
      terminalTheme: _darkTerminalTheme(
        bg: const Color(0xFF002B36),
        fg: const Color(0xFF93A1A1),
        cursor: const Color(0xFF2AA198),
        selection: const Color(0x552AA198),
      ),
    ),
    'Clean Light': AppThemePalette(
      bgDeep: const Color(0xFFE9ECF2),
      bgSidebar: const Color(0xFFF2F4F8),
      bgPanel: const Color(0xFFFFFFFF),
      bgSurface: const Color(0xFFF7F8FA),
      bgHeader: const Color(0xFFEAECEF),
      accentPurple: const Color(0xFF4F46E5),
      accentPink: const Color(0xFFDB2777),
      statusGreen: const Color(0xFF10B981),
      statusAmber: const Color(0xFFD97706),
      borderSubtle: const Color(0xFFCBD5E1),
      borderMedium: const Color(0xFF94A3B8),
      textPrimary: const Color(0xFF0F172A),
      textSecondary: const Color(0xFF475569),
      textMuted: const Color(0xFF64748B),
      windowGradient: const [
        Color(0xFFF8FAFC),
        Color(0xFFF1F5F9),
        Color(0xFFE2E8F0),
      ],
      terminalBg: const Color(0xFFFAFAFC),
      terminalTheme: const TerminalTheme(
        cursor: Color(0xFF4F46E5),
        selection: Color(0x444F46E5),
        foreground: Color(0xFF1E293B),
        background: Color(0xFFFAFAFC),
        black: Color(0xFF1E293B),
        red: Color(0xFFDC2626),
        green: Color(0xFF16A34A),
        yellow: Color(0xFFCA8A04),
        blue: Color(0xFF2563EB),
        magenta: Color(0xFF9333EA),
        cyan: Color(0xFF0891B2),
        white: Color(0xFF475569),
        brightBlack: Color(0xFF64748B),
        brightRed: Color(0xFFEF4444),
        brightGreen: Color(0xFF22C55E),
        brightYellow: Color(0xFFEAB308),
        brightBlue: Color(0xFF3B82F6),
        brightMagenta: Color(0xFFA855F7),
        brightCyan: Color(0xFF06B6D4),
        brightWhite: Color(0xFF0F172A),
        searchHitBackground: Color(0xFF4F46E5),
        searchHitBackgroundCurrent: Color(0xFFDB2777),
        searchHitForeground: Color(0xFFFFFFFF),
      ),
    ),
  };

  static AppThemePalette _current = palettes['Midnight Purple']!;

  static List<String> get themeNames => palettes.keys.toList();

  static File? _themeFile() {
    try {
      String? baseDir;
      if (Platform.isMacOS) {
        final home = Platform.environment['HOME'];
        if (home != null && home.isNotEmpty) {
          baseDir = '$home/Library/Application Support/sd_ssh_terminal';
        }
      } else if (Platform.isWindows) {
        final appData = Platform.environment['APPDATA'];
        if (appData != null && appData.isNotEmpty) {
          baseDir = '$appData\\sd_ssh_terminal';
        }
      } else {
        final xdg = Platform.environment['XDG_DATA_HOME'];
        final home = Platform.environment['HOME'];
        if (xdg != null && xdg.isNotEmpty) {
          baseDir = '$xdg/sd_ssh_terminal';
        } else if (home != null && home.isNotEmpty) {
          baseDir = '$home/.local/share/sd_ssh_terminal';
        }
      }
      if (baseDir == null) return null;
      return File('$baseDir${Platform.pathSeparator}theme');
    } catch (_) {
      return null;
    }
  }

  static void loadSavedTheme() {
    try {
      final file = _themeFile();
      if (file != null && file.existsSync()) {
        final saved = file.readAsStringSync().trim();
        if (palettes.containsKey(saved)) {
          applyTheme(saved, persist: false);
        }
      }
    } catch (_) {}
  }

  static void applyTheme(String name, {bool persist = true}) {
    _current = palettes[name] ?? palettes['Midnight Purple']!;
    if (persist && palettes.containsKey(name)) {
      try {
        final file = _themeFile();
        if (file != null) {
          Directory(file.parent.path).createSync(recursive: true);
          file.writeAsStringSync(name);
        }
      } catch (_) {}
    }
  }

  static Color get bgDeep => _current.bgDeep;
  static Color get bgSidebar => _current.bgSidebar;
  static Color get bgPanel => _current.bgPanel;
  static Color get bgSurface => _current.bgSurface;
  static Color get bgHeader => _current.bgHeader;
  static Color get accentPurple => _current.accentPurple;
  static Color get accentPink => _current.accentPink;
  static Color get statusGreen => _current.statusGreen;
  static Color get statusAmber => _current.statusAmber;
  static Color get borderSubtle => _current.borderSubtle;
  static Color get borderMedium => _current.borderMedium;
  static Color get textPrimary => _current.textPrimary;
  static Color get textSecondary => _current.textSecondary;
  static Color get textMuted => _current.textMuted;
  static List<Color> get windowGradient => _current.windowGradient;
  static Color get terminalBg => _current.terminalBg;
  static TerminalTheme get terminalTheme => _current.terminalTheme;

  static TerminalTheme _darkTerminalTheme({
    required Color bg,
    required Color fg,
    required Color cursor,
    required Color selection,
  }) {
    return TerminalTheme(
      cursor: cursor,
      selection: selection,
      foreground: fg,
      background: bg,
      black: const Color(0xFF1E1A2E),
      red: const Color(0xFFF87171),
      green: const Color(0xFF34D399),
      yellow: const Color(0xFFFBBF24),
      blue: const Color(0xFF60A5FA),
      magenta: const Color(0xFFC084FC),
      cyan: const Color(0xFF22D3EE),
      white: const Color(0xFFE2E8F0),
      brightBlack: const Color(0xFF64748B),
      brightRed: const Color(0xFFFCA5A5),
      brightGreen: const Color(0xFF6EE7B7),
      brightYellow: const Color(0xFFFDE68A),
      brightBlue: const Color(0xFF93C5FD),
      brightMagenta: const Color(0xFFE879F9),
      brightCyan: const Color(0xFF67E8F9),
      brightWhite: const Color(0xFFFFFFFF),
      searchHitBackground: const Color(0xFF9B4DFF),
      searchHitBackgroundCurrent: const Color(0xFFFF5EC4),
      searchHitForeground: const Color(0xFFFFFFFF),
    );
  }
}
