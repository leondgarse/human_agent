import 'dart:convert';

import 'progress.dart';

const _format = 'human-skills-backup';
const _version = 1;

/// A backup file that can't be used. [message] is shown to the learner.
class BackupException implements Exception {
  final String message;
  const BackupException(this.message);

  @override
  String toString() => message;
}

class Backup {
  final AppData data;

  /// When the file was made, or null if the file doesn't say.
  final DateTime? exportedAt;

  const Backup(this.data, this.exportedAt);
}

String backupFileName(DateTime now) => 'human-skills-${dayKey(now)}.json';

String encodeBackup(AppData data, DateTime now) =>
    const JsonEncoder.withIndent('  ').convert({
      'format': _format,
      'version': _version,
      'exportedAt': now.toUtc().toIso8601String(),
      'data': jsonDecode(data.toJsonString()),
    });

/// Reads a file made by [encodeBackup]. Checks everything up front, since the
/// result replaces the learner's data. Throws [BackupException].
Backup decodeBackup(String text) {
  final Object? root;
  try {
    root = jsonDecode(text.startsWith('\uFEFF') ? text.substring(1) : text);
  } on FormatException {
    throw const BackupException('This file is not a Human Skills backup.');
  }
  if (root is! Map || root['format'] != _format) {
    throw const BackupException('This file is not a Human Skills backup.');
  }
  final version = root['version'];
  if (version is int && version > _version) {
    throw const BackupException(
        'This backup was made by a newer version of the app. Update the app, then try again.');
  }
  const damaged = BackupException('This backup is damaged and can’t be read.');
  if (version != _version || root['data'] is! Map) throw damaged;
  final AppData data;
  try {
    data = AppData.fromJsonString(jsonEncode(root['data']));
  } catch (_) {
    throw damaged;
  }
  if (!_isValid(data)) throw damaged;
  final at = root['exportedAt'];
  return Backup(
    // The log and the drill history are kept oldest first.
    data.copyWith(
        drills: sortedDrills(data.drills),
        logs: [...data.logs]..sort((a, b) {
            final c = a.day.compareTo(b.day);
            return c != 0 ? c : a.id.compareTo(b.id);
          })),
    at is String ? DateTime.tryParse(at)?.toLocal() : null,
  );
}

/// Installed skills aren't checked: the app skips ones it can't parse, and a
/// stricter parser must not lock learners out of an old backup.
bool _isValid(AppData d) =>
    d.dailyGoal > 0 &&
    (d.reminderMinutes ?? 0) >= 0 &&
    (d.reminderMinutes ?? 0) < 24 * 60 &&
    d.xpByDay.entries.every((e) => _isDay(e.key) && e.value >= 0) &&
    d.reviews.values.every((r) =>
        _isDay(r.due) &&
        r.box >= 0 &&
        r.box < reviewIntervals.length &&
        r.reps >= 0) &&
    d.logs.every(
        (e) => _isDay(e.day) && e.values.values.every((v) => v.isFinite)) &&
    d.drills.every((e) =>
        _isDay(e.day) &&
        (e.reps ?? 0) >= 0 &&
        (e.seconds ?? 0) >= 0 &&
        (e.value ?? 0).isFinite);

/// A real date in the form yyyy-mm-dd.
bool _isDay(String s) {
  final d = DateTime.tryParse(s);
  return d != null && dayKey(d) == s;
}
