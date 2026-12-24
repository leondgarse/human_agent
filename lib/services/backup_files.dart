import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Saves and opens backup files with the system dialogs. Override in tests.
class BackupFiles {
  const BackupFiles();

  /// Returns false if the learner cancelled.
  Future<bool> save(String name, String text) async {
    final uri = await FilePicker.saveFile(
      fileName: name,
      bytes: utf8.encode(text),
      mimeType: 'application/json',
    );
    // A browser download has no location to report.
    return uri != null || kIsWeb;
  }

  /// The chosen file's text, or null if the learner cancelled. Any file can be
  /// picked: Android often doesn't know the type of a .json file.
  Future<String?> open() async {
    final file = await FilePicker.pickFile();
    if (file == null) return null;
    return utf8.decode(await file.readAsBytes(), allowMalformed: true);
  }
}

final backupFilesProvider = Provider<BackupFiles>((_) => const BackupFiles());
