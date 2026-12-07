import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:human_agent_protocol/services/catalog.dart';
import 'package:human_agent_protocol/services/skill_parser.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('bundled skills come from the asset bundle', () async {
    final svc = CatalogService(client: MockClient((_) async => http.Response('', 404)));
    final list = await svc.bundled();
    expect(list.map((e) => e.id), containsAll(['freestyle_swimming', 'guitar_basics']));
    expect(list.every((e) => e.markdown != null), isTrue);
  });

  test('registry entries override bundled ones only when newer', () async {
    final index = jsonDecode(File('skills/index.json').readAsStringSync()) as Map;
    final skills = (index['skills'] as List).cast<Map>();
    final guitar = Map<String, dynamic>.from(skills.firstWhere((s) => s['id'] == 'guitar_basics'))
      ..['version'] = 99;
    final remoteOnly = {
      ...Map<String, dynamic>.from(guitar),
      'id': 'cooking',
      'file': 'cooking.md',
      'name': 'Cooking',
      'version': 1,
    };
    final svc = CatalogService(
      client: MockClient((req) async {
        expect(req.url.toString(), '$registryRawBase/index.json');
        return http.Response(
            jsonEncode({'version': 1, 'skills': [...skills, guitar, remoteOnly]}), 200,
            headers: {'content-type': 'application/json; charset=utf-8'});
      }),
    );
    final cat = await svc.load();
    expect(cat.online, isTrue);
    final byId = {for (final e in cat.entries) e.id: e};
    expect(byId['cooking']!.url, '$registryRawBase/cooking.md');
    expect(byId['guitar_basics']!.version, 99);
    expect(byId['guitar_basics']!.markdown, isNull, reason: 'must download newer');
    expect(byId['freestyle_swimming']!.markdown, isNotNull, reason: 'bundled kept');
    expect(byId['guitar_basics']!.color, 0xF97316);
  });

  test('offline falls back to bundled', () async {
    final svc = CatalogService(client: MockClient((_) async => throw const SocketException('x')));
    final cat = await svc.load();
    expect(cat.online, isFalse);
    expect(cat.entries, isNotEmpty);
  });

  test('github blob links are fetched from raw', () async {
    Uri? got;
    final svc = CatalogService(client: MockClient((req) async {
      got = req.url;
      return http.Response('ok', 200);
    }));
    await svc.fetchUrl(Uri.parse('https://github.com/a/b/blob/main/skills/x.md'));
    expect(got.toString(), 'https://raw.githubusercontent.com/a/b/main/skills/x.md');
  });

  test('share link opens GitHub new-file editor pre-filled', () async {
    final md = await rootBundle.loadString('skills/guitar_basics.md');
    final uri = shareToRegistryUri(const SkillParser().parse(md));
    expect(uri.host, 'github.com');
    expect(uri.path, '/$registryRepo/new/$registryBranch/skills');
    expect(uri.queryParameters['filename'], 'guitar_basics.md');
    expect(uri.queryParameters['value'], md);
  });
}
