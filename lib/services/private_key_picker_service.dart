import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:sd_ssh_terminal/l10n/app_l10n.dart';
import 'package:sd_ssh_terminal/services/local_fs_service.dart';

class PrivateKeyPickerService {
  PrivateKeyPickerService._();

  static Future<String?> pickPrivateKeyPath() async {
    final home = LocalFsService.homeDirectory;
    final sshDir = Directory('$home/.ssh');
    final initialDirectory =
        sshDir.existsSync() ? sshDir.path : home;

    final file = await FilePicker.pickFile(
      dialogTitle: l10n('Select Private Key', 'Private Key Seç'),
      type: FileType.any,
      initialDirectory: initialDirectory,
    );

    if (file == null) return null;
    final absolute = file.path;
    if (absolute == null || absolute.isEmpty) return null;
    return toDisplayPath(absolute);
  }

  static String toDisplayPath(String absolutePath) {
    final home = LocalFsService.homeDirectory;
    if (home.isNotEmpty &&
        absolutePath.length > home.length &&
        absolutePath.startsWith('$home/')) {
      return '~/${absolutePath.substring(home.length + 1)}';
    }
    return absolutePath;
  }

  static String toAbsolutePath(String path) {
    final trimmed = path.trim();
    if (trimmed.isEmpty) return trimmed;
    if (trimmed.startsWith('~/')) {
      final home = LocalFsService.homeDirectory;
      return '$home/${trimmed.substring(2)}';
    }
    if (trimmed == '~') {
      return LocalFsService.homeDirectory;
    }
    return trimmed;
  }
}