import 'package:yaml/yaml.dart';
import '../models/skill_profile.dart';

class MarkdownParserService {
  SkillProfile parseSkillFile(String fileContent) {
    final frontmatterRegex = RegExp(r'^---\n([\s\S]*?)\n---\n([\s\S]*)');
    final match = frontmatterRegex.firstMatch(fileContent);

    if (match == null) {
      throw Exception('Invalid markdown format: Missing YAML frontmatter');
    }

    final yamlString = match.group(1)!;
    final markdownBody = match.group(2)!.trim();
    final yamlMap = loadYaml(yamlString);
    final profileId = yamlMap['id']?.toString() ?? 'unknown_profile';

    final Map<String, int> metrics = {};
    if (yamlMap['target_metrics'] != null) {
      (yamlMap['target_metrics'] as Map).forEach((key, value) {
        metrics[key.toString()] = value as int;
      });
    }

    final List<String> tags = [];
    if (yamlMap['tags'] != null) {
      for (final tag in (yamlMap['tags'] as List)) {
        tags.add(tag.toString());
      }
    }

    String title = 'Unknown Skill';
    String description = '';
    final lines = markdownBody.split('\n');
    bool foundTitle = false;

    for (final line in lines) {
      if (line.trim().startsWith('# ') && !foundTitle) {
        title = line.trim().replaceFirst('# ', '');
        foundTitle = true;
      } else if (foundTitle &&
          !line.trim().startsWith('- [ ]') &&
          !line.trim().startsWith('#') &&
          line.trim().isNotEmpty) {
        description += '${line.trim()} ';
      } else if (line.trim().startsWith('- [ ]')) {
        break;
      }
    }

    final tasks = _parseTasks(markdownBody, profileId, tags);

    return SkillProfile(
      id: profileId,
      title: title,
      description: description.trim(),
      targetMetrics: metrics,
      tags: tags,
      tasks: tasks,
    );
  }

  List<SkillTask> _parseTasks(
      String body, String profileId, List<String> tags) {
    final lines = body.split('\n');
    final tasks = <SkillTask>[];
    int taskIndex = 0;
    int i = 0;

    // Main task: unindented "- [ ] title {points:N, ...}"
    final mainRx = RegExp(
      r'^- \[ \] (.*?)\s*\{points:(\d+)'
      r'(?:,\s*type:(once|daily|weekly|monthly|yearly))?'
      r'(?:,\s*repeat:(\d+))?'
      r'(?:,\s*due:(\d{2}:\d{2}))?'
      r'(?:,\s*dues:\[([^\]]*)\])?'
      r'(?:,\s*weekdays:\[([^\]]*)\])?\}',
    );

    // Sub-task: 2-space-indented "  - [ ] title {points:N}"
    final subRx = RegExp(
      r'^  - \[ \] (.*?)\s*\{points:(\d+)'
      r'(?:,\s*type:(once|daily|weekly|monthly|yearly))?\}',
    );

    // Media line: "  [image:url]" or "  [video:url]"
    final mediaRx = RegExp(r'^\s*\[(image|video):([^\]]+)\]');

    while (i < lines.length) {
      final line = lines[i];
      final m = mainRx.firstMatch(line);

      if (m != null) {
        final taskId = '${profileId}_task_$taskIndex';
        final rawTitle = m.group(1)!.trim();
        final points = int.parse(m.group(2)!);
        final scheduleType =
            m.group(3) ?? _inferScheduleType(rawTitle, tags);
        final repeatCount = int.tryParse(m.group(4) ?? '') ?? 1;
        final dueTime = m.group(5);
        final duesRaw = m.group(6);
        final weekdaysRaw = m.group(7);

        final instanceDueTimes = duesRaw != null
            ? duesRaw
                .split(',')
                .map((s) => s.trim())
                .where((s) => s.isNotEmpty)
                .toList()
            : <String>[];

        final weekdays = weekdaysRaw != null
            ? weekdaysRaw
                .split(',')
                .map((s) => int.tryParse(s.trim()) ?? 0)
                .where((n) => n >= 1 && n <= 7)
                .toList()
            : <int>[];

        i++;

        // Collect sub-tasks, media, and description lines that follow
        final subTasks = <SkillTask>[];
        final mediaUrls = <String>[];
        final descParts = <String>[];
        int subIdx = 0;

        while (i < lines.length) {
          final next = lines[i];

          final subM = subRx.firstMatch(next);
          final mediaM = mediaRx.firstMatch(next);

          if (subM != null) {
            subTasks.add(SkillTask(
              id: '${taskId}_sub_$subIdx',
              title: subM.group(1)!.trim(),
              points: int.parse(subM.group(2)!),
              scheduleType: subM.group(3) ?? scheduleType,
            ));
            subIdx++;
            i++;
          } else if (mediaM != null) {
            mediaUrls.add('${mediaM.group(1)}:${mediaM.group(2).toString().trim()}');
            i++;
          } else if (next.startsWith('- [ ]') || next.startsWith('# ')) {
            // Next top-level item — stop looking ahead
            break;
          } else if (next.trim().isNotEmpty) {
            descParts.add(next.trim());
            i++;
          } else {
            i++;
          }
        }

        tasks.add(SkillTask(
          id: taskId,
          title: rawTitle,
          points: points,
          scheduleType: scheduleType,
          repeatCount: repeatCount,
          dueTime: dueTime,
          instanceDueTimes: instanceDueTimes,
          weekdays: weekdays,
          description: descParts.isEmpty ? null : descParts.join(' '),
          mediaUrls: mediaUrls,
          subTasks: subTasks,
        ));
        taskIndex++;
      } else {
        i++;
      }
    }

    return tasks;
  }

  String _inferScheduleType(String taskTitle, List<String> tags) {
    final lower = taskTitle.toLowerCase();
    if (lower.contains('(daily)')) return 'daily';
    if (lower.contains('(weekly)')) return 'weekly';
    if (tags.contains('Daily')) return 'daily';
    if (tags.contains('Weekly')) return 'weekly';
    return 'once';
  }
}
