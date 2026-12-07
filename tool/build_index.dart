// Validates every skill in skills/ and regenerates skills/index.json.
//
//   dart run tool/build_index.dart          # rebuild
//   dart run tool/build_index.dart --check  # fail if index.json is stale (CI)
import 'dart:convert';
import 'dart:io';

import 'package:human_agent_protocol/services/skill_index.dart';

void main(List<String> args) {
  final dir = Directory('skills');
  final result = buildIndex(dir);
  if (result.errors.isNotEmpty) {
    for (final e in result.errors) {
      stderr.writeln(e);
    }
    exit(1);
  }
  final json = '${const JsonEncoder.withIndent('  ').convert(result.index)}\n';
  final file = File('skills/index.json');
  if (args.contains('--check')) {
    if (!file.existsSync() || file.readAsStringSync() != json) {
      stderr.writeln('skills/index.json is out of date. Run: dart run tool/build_index.dart');
      exit(1);
    }
    stdout.writeln('index.json is up to date (${result.count} skills).');
    return;
  }
  file.writeAsStringSync(json);
  stdout.writeln('Wrote skills/index.json with ${result.count} skills.');
}
