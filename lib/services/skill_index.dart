import 'dart:io';

import '../models/skill.dart';
import 'skill_parser.dart';

/// Pure-Dart index builder shared by `tool/build_index.dart` and tests.
/// (Does not import Flutter, so it runs with plain `dart run`.)
class IndexResult {
  final Map<String, dynamic> index;
  final List<String> errors;
  final int count;
  const IndexResult(this.index, this.errors, this.count);
}

IndexResult buildIndex(Directory dir) {
  final errors = <String>[];
  final entries = <Map<String, dynamic>>[];
  final ids = <String, String>{};
  final files = dir
      .listSync()
      .whereType<File>()
      .where((f) => f.path.endsWith('.md') && !f.path.endsWith('README.md'))
      .toList()
    ..sort((a, b) => a.path.compareTo(b.path));

  for (final f in files) {
    final name = f.uri.pathSegments.last;
    try {
      final Skill s = const SkillParser().parse(f.readAsStringSync());
      if (ids.containsKey(s.id)) {
        errors.add('$name: id "${s.id}" is already used by ${ids[s.id]}');
        continue;
      }
      if ('${s.id}.md' != name) {
        errors.add('$name: file name must match the id ("${s.id}.md")');
        continue;
      }
      ids[s.id] = name;
      entries.add({
        'id': s.id,
        'file': name,
        'name': s.name,
        'description': s.description,
        'icon': s.icon,
        'color': '#${s.color.toRadixString(16).padLeft(6, '0').toUpperCase()}',
        'level': s.level,
        'author': s.author,
        'tags': s.tags,
        'version': s.version,
        'lessons': s.lessons.length,
        'drills': s.drillCount,
        if (s.videoCount > 0) 'videos': s.videoCount,
        if (s.routines.isNotEmpty) 'routines': s.routines.length,
      });
    } on SkillFormatException catch (e) {
      errors.add('$name: $e');
    }
  }
  return IndexResult({'version': 1, 'skills': entries}, errors, entries.length);
}
