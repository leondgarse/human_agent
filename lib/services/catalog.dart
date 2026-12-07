import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import '../models/skill.dart';
import 'skill_parser.dart';

/// Where shared skills live. Contributors add files under `skills/` via PR.
const registryRepo = 'leondgarse/human_agent';
const registryBranch = 'main';
const registryRawBase =
    'https://raw.githubusercontent.com/$registryRepo/$registryBranch/skills';

/// GitHub's web editor with a new file pre-filled. For people without write
/// access GitHub forks the repo and offers to open a pull request.
Uri shareToRegistryUri(Skill skill) => Uri.https(
      'github.com',
      '/$registryRepo/new/$registryBranch/skills',
      {'filename': '${skill.id}.md', 'value': skill.source},
    );

/// A skill available to add, from the app bundle or the online registry.
class CatalogEntry {
  final String id;
  final String name;
  final String description;
  final String icon;
  final int color;
  final String? level;
  final String? author;
  final List<String> tags;
  final int version;
  final int lessons;
  final int drills;
  final int videos;
  final int routines;

  /// Markdown when already available locally (bundled).
  final String? markdown;

  /// Download URL for registry entries.
  final String? url;

  const CatalogEntry({
    required this.id,
    required this.name,
    required this.description,
    required this.icon,
    required this.color,
    required this.level,
    required this.author,
    required this.tags,
    required this.version,
    required this.lessons,
    required this.drills,
    this.videos = 0,
    this.routines = 0,
    this.markdown,
    this.url,
  });

  factory CatalogEntry.fromSkill(Skill s, {String? markdown, String? url}) =>
      CatalogEntry(
        id: s.id,
        name: s.name,
        description: s.description,
        icon: s.icon,
        color: s.color,
        level: s.level,
        author: s.author,
        tags: s.tags,
        version: s.version,
        lessons: s.lessons.length,
        drills: s.drillCount,
        videos: s.videoCount,
        routines: s.routines.length,
        markdown: markdown,
        url: url,
      );

  /// One entry of `skills/index.json` (see tool/build_index.dart).
  factory CatalogEntry.fromIndexJson(Map<String, dynamic> j) => CatalogEntry(
        id: j['id'] as String,
        name: j['name'] as String,
        description: j['description'] as String? ?? '',
        icon: j['icon'] as String? ?? '⭐',
        color: int.tryParse(
            (j['color'] as String? ?? '').replaceFirst('#', ''),
            radix: 16) ??
            0x6366F1,
        level: j['level'] as String?,
        author: j['author'] as String?,
        tags: List<String>.from(j['tags'] as List? ?? const []),
        version: j['version'] as int? ?? 1,
        lessons: j['lessons'] as int? ?? 0,
        drills: j['drills'] as int? ?? 0,
        videos: j['videos'] as int? ?? 0,
        routines: j['routines'] as int? ?? 0,
        url: '$registryRawBase/${j['file']}',
      );

}

class Catalog {
  final List<CatalogEntry> entries;

  /// False when the online registry could not be reached.
  final bool online;

  const Catalog(this.entries, {required this.online});
}

class CatalogService {
  final AssetBundle bundle;
  final http.Client client;

  CatalogService({AssetBundle? bundle, http.Client? client})
      : bundle = bundle ?? rootBundle,
        client = client ?? http.Client();

  Future<List<CatalogEntry>> bundled() async {
    final manifest = await AssetManifest.loadFromAssetBundle(bundle);
    final files = manifest
        .listAssets()
        .where((p) => p.startsWith('skills/') && p.endsWith('.md'))
        .where((p) => !p.endsWith('README.md'));
    final out = <CatalogEntry>[];
    for (final f in files) {
      final md = await bundle.loadString(f);
      try {
        out.add(CatalogEntry.fromSkill(const SkillParser().parse(md),
            markdown: md));
      } catch (_) {}
    }
    return out;
  }

  Future<List<CatalogEntry>> remote() async {
    final res = await client
        .get(Uri.parse('$registryRawBase/index.json'))
        .timeout(const Duration(seconds: 8));
    if (res.statusCode != 200) {
      throw Exception('Registry returned ${res.statusCode}');
    }
    final j = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
    return [
      for (final e in j['skills'] as List)
        CatalogEntry.fromIndexJson(Map<String, dynamic>.from(e as Map)),
    ];
  }

  /// Bundled skills merged with the registry; the newer version wins.
  Future<Catalog> load() async {
    final byId = {for (final e in await bundled()) e.id: e};
    var online = true;
    try {
      for (final r in await remote()) {
        final local = byId[r.id];
        if (local == null || r.version > local.version) byId[r.id] = r;
      }
    } catch (_) {
      online = false;
    }
    final list = byId.values.toList()
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    return Catalog(list, online: online);
  }

  /// Markdown for an entry, downloading it if needed.
  Future<String> fetch(CatalogEntry e) async {
    if (e.markdown != null) return e.markdown!;
    return fetchUrl(Uri.parse(e.url!));
  }

  /// Downloads Markdown from any URL. GitHub "blob" links are rewritten to raw.
  Future<String> fetchUrl(Uri url) async {
    var u = url;
    if (u.host == 'github.com' && u.pathSegments.contains('blob')) {
      final seg = [...u.pathSegments]..remove('blob');
      u = Uri.https('raw.githubusercontent.com', '/${seg.join('/')}');
    }
    final res = await client.get(u).timeout(const Duration(seconds: 10));
    if (res.statusCode != 200) {
      throw Exception('Download failed (${res.statusCode}).');
    }
    return utf8.decode(res.bodyBytes);
  }
}

final catalogServiceProvider = Provider<CatalogService>((_) => CatalogService());

final catalogProvider = FutureProvider<Catalog>(
    (ref) => ref.watch(catalogServiceProvider).load());
