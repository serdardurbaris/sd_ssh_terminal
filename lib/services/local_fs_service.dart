import 'dart:io';

import 'package:sd_ssh_terminal/models/ssh_models.dart';

class LocalFsService {
  static String get homeDirectory =>
      Platform.environment['HOME'] ?? Platform.pathSeparator;

  static List<FileEntry> listDirectory(String path) {
    final dir = Directory(path);
    if (!dir.existsSync()) return [];

    final entries = <FileEntry>[];
    try {
      for (final entity in dir.listSync(followLinks: false)) {
        final name = entity.uri.pathSegments
            .where((segment) => segment.isNotEmpty)
            .lastOrNull;
        if (name == null || name.isEmpty) continue;

        final stat = entity.statSync();
        final isDir = stat.type == FileSystemEntityType.directory;
        entries.add(
          FileEntry(
            name: name,
            fullPath: entity.path,
            isDirectory: isDir,
            sizeBytes: isDir ? 0 : stat.size,
            modified: stat.modified,
          ),
        );
      }
    } catch (_) {
      // Permission-restricted directories return partial or empty list.
    }

    entries.sort((a, b) {
      if (a.isDirectory != b.isDirectory) {
        return a.isDirectory ? -1 : 1;
      }
      return a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });
    return entries;
  }

  static String parentDirectory(String path) {
    final dir = Directory(path);
    final parent = dir.parent;
    return parent.path;
  }
}
