import 'dart:io' show Directory, File, Platform;

import 'package:flutter/foundation.dart';

class AppL10n {
  static final ValueNotifier<String> notifier = ValueNotifier<String>('en');

  static String get language => notifier.value;
  static bool get isTr => notifier.value == 'tr';

  static File? _languageFile() {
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
      return File('$baseDir${Platform.pathSeparator}language');
    } catch (_) {
      return null;
    }
  }

  static void loadSavedLanguage() {
    try {
      final file = _languageFile();
      if (file != null && file.existsSync()) {
        final saved = file.readAsStringSync().trim().toLowerCase();
        if (saved == 'tr' || saved == 'en') {
          notifier.value = saved;
        }
      }
    } catch (_) {}
  }

  static void setLanguage(String code) {
    final normalized = code.toLowerCase().startsWith('tr') ? 'tr' : 'en';
    if (notifier.value != normalized) {
      notifier.value = normalized;
    }
    try {
      final file = _languageFile();
      if (file != null) {
        Directory(file.parent.path).createSync(recursive: true);
        file.writeAsStringSync(normalized);
      }
    } catch (_) {}
  }
}

String l10n(String en, String tr) => AppL10n.isTr ? tr : en;
