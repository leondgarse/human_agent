import 'dart:io';
import 'dart:ui' show ImageFilter;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:file_selector/file_selector.dart';
import 'package:url_launcher/url_launcher.dart';
import '../models/skill_profile.dart';
import '../services/markdown_parser_service.dart';
import '../state/human_agent_state.dart';

// ── Calendar integration ──────────────────────────────────────────────────────

Future<void> launchCalendarUrl(SkillTask task) async {
  final now = DateTime.now();
  final timeStr = task.dueTime ?? '09:00';
  final parts = timeStr.split(':');
  final hour = int.tryParse(parts[0]) ?? 9;
  final minute = int.tryParse(parts.length > 1 ? parts[1] : '0') ?? 0;
  final start = DateTime(now.year, now.month, now.day, hour, minute);
  final end = start.add(const Duration(minutes: 30));

  String fmt(DateTime d) =>
      '${d.year}${d.month.toString().padLeft(2, '0')}${d.day.toString().padLeft(2, '0')}'
      'T${d.hour.toString().padLeft(2, '0')}${d.minute.toString().padLeft(2, '0')}00';

  final rrule = task.isWeekly
      ? 'RRULE:FREQ%3DWEEKLY'
      : task.isMonthly
          ? 'RRULE:FREQ%3DMONTHLY'
          : 'RRULE:FREQ%3DDAILY';
  final uri = Uri.parse(
    'https://calendar.google.com/calendar/render?action=TEMPLATE'
    '&text=${Uri.encodeComponent(task.title)}'
    '&dates=${fmt(start)}/${fmt(end)}'
    '&recur=$rrule',
  );
  if (await canLaunchUrl(uri)) {
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }
}

// ── Skill export / import ─────────────────────────────────────────────────────

Future<void> exportSkillToFile(BuildContext context, SkillProfile skill) async {
  final markdown = skill.toMarkdown();
  const group = XTypeGroup(label: 'Markdown', extensions: ['md']);
  final location = await getSaveLocation(
    acceptedTypeGroups: [group],
    suggestedName: '${skill.id}.md',
  );
  if (location == null) return; // user cancelled

  try {
    await File(location.path).writeAsString(markdown);
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('Exported to ${location.path}',
            style: const TextStyle(fontFamily: 'monospace')),
        backgroundColor: AppColors.success,
        behavior: SnackBarBehavior.floating,
      ));
    }
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('Export failed: $e',
            style: const TextStyle(fontFamily: 'monospace')),
        backgroundColor: AppColors.strength,
        behavior: SnackBarBehavior.floating,
      ));
    }
  }
}

Future<void> importSkillFromFile(BuildContext context, WidgetRef ref) async {
  const group = XTypeGroup(label: 'Markdown', extensions: ['md']);
  final xFile = await openFile(acceptedTypeGroups: [group]);
  if (xFile == null) return; // user cancelled

  try {
    final content = await xFile.readAsString();
    // Validate by parsing
    final parser = MarkdownParserService();
    final skill = parser.parseSkillFile(content);

    if (!context.mounted) return;

    // Check for duplicate ID
    final metrics = ref.read(humanAgentProvider).value;
    final alreadyCustom =
        metrics?.customSkillMarkdowns.any((md) => md.contains('id: ${skill.id}')) ??
            false;
    if (alreadyCustom) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('A custom skill with this ID already exists.',
            style: TextStyle(fontFamily: 'monospace')),
        backgroundColor: AppColors.warning,
        behavior: SnackBarBehavior.floating,
      ));
      return;
    }

    await ref.read(humanAgentProvider.notifier).addCustomSkill(content);
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('Imported "${skill.title}"',
            style: const TextStyle(fontFamily: 'monospace')),
        backgroundColor: AppColors.success,
        behavior: SnackBarBehavior.floating,
      ));
    }
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('Import failed: $e',
            style: const TextStyle(fontFamily: 'monospace')),
        backgroundColor: AppColors.strength,
        behavior: SnackBarBehavior.floating,
      ));
    }
  }
}

// ── Tab definition ────────────────────────────────────────────────────────────

enum HAPTab {
  daily('Daily', Color(0xFF43A047), ['daily']),
  weekly('Weekly', Color(0xFF3949AB), ['weekly']),
  monthly('Monthly', Color(0xFFD81B60), ['monthly']),
  yearly('Yearly', Color(0xFFE64A19), ['yearly']),
  noLimit('No Limit', Color(0xFF546E7A), ['once']),
  marketplace('Market', Color(0xFF8E24AA), []);

  const HAPTab(this.label, this.color, this.scheduleTypes);
  final String label;
  final Color color;
  final List<String> scheduleTypes;
}

// ── Design tokens ─────────────────────────────────────────────────────────────

class AppColors {
  static const notebookBg = Color(0xFFF8F7F2);
  static const paperBg = Color(0xFFFFFFF9);
  static const ruleLine = Color(0xFFE8EDF0);
  static const marginLineColor = Color(0xFFFFCDD2);
  static const surface = Color(0xFFFFFFFF);
  static const border = Color(0xFFE2E8F0);
  static const borderStrong = Color(0xFFCBD5E1);

  static const textPrimary = Color(0xFF1E293B);
  static const textSecondary = Color(0xFF64748B);
  static const textMuted = Color(0xFF94A3B8);

  static const wisdom = Color(0xFF2563EB);
  static const wisdomBg = Color(0xFFEFF6FF);
  static const strength = Color(0xFFDC2626);
  static const strengthBg = Color(0xFFFEF2F2);
  static const endurance = Color(0xFFD97706);
  static const enduranceBg = Color(0xFFFFFBEB);

  static const success = Color(0xFF16A34A);
  static const successBg = Color(0xFFF0FDF4);
  static const warning = Color(0xFFCA8A04);
  static const warningBg = Color(0xFFFEFCE8);
  static const surfaceSubtle = Color(0xFFF3F4F6);
}

// ── Notebook ruled-lines background ──────────────────────────────────────────

class _NotebookPainter extends CustomPainter {
  final Color ruleColor;
  final Color marginColor;

  const _NotebookPainter({required this.ruleColor, required this.marginColor});

  @override
  void paint(Canvas canvas, Size size) {
    final rulePaint = Paint()
      ..color = ruleColor
      ..strokeWidth = 0.7;
    for (double y = 36; y < size.height; y += 36) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), rulePaint);
    }
    final marginPaint = Paint()
      ..color = marginColor
      ..strokeWidth = 1.5;
    canvas.drawLine(const Offset(58, 0), Offset(58, size.height), marginPaint);
  }

  @override
  bool shouldRepaint(_NotebookPainter old) =>
      old.ruleColor != ruleColor || old.marginColor != marginColor;
}

// ── Main screen ───────────────────────────────────────────────────────────────

class MissionControl extends ConsumerStatefulWidget {
  const MissionControl({super.key});

  @override
  ConsumerState<MissionControl> createState() => _MissionControlState();
}

class _MissionControlState extends ConsumerState<MissionControl>
    with SingleTickerProviderStateMixin {
  final MarkdownParserService _parser = MarkdownParserService();
  final List<SkillProfile> _marketplaceSkills = [];
  bool _isLoading = true;
  bool _profileOpen = false;
  HAPTab _currentTab = HAPTab.daily;
  late final PageController _pageController;

  @override
  void initState() {
    super.initState();
    _pageController = PageController();
    _loadSkills();
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  Future<void> _loadSkills() async {
    try {
      final files = [
        'assets/skills/morning_routine.md',
        'assets/skills/deploy_openclaw.md',
        'assets/skills/gym_workout.md',
        'assets/skills/work_life_balance.md',
      ];
      final contents =
          await Future.wait(files.map((f) => rootBundle.loadString(f)));
      setState(() {
        _marketplaceSkills.addAll(contents.map(_parser.parseSkillFile));
        _isLoading = false;
      });
      ref.read(humanAgentProvider.notifier).evaluateDailyDaemon();
    } catch (_) {
      setState(() => _isLoading = false);
    }
  }

  List<SkillProfile> _getActiveSkills(HumanMetrics m) {
    final active = <SkillProfile>[];
    for (final s in _marketplaceSkills) {
      if (m.activeSkills.contains(s.id)) active.add(s);
    }
    for (final md in m.customSkillMarkdowns) {
      try {
        active.add(_parser.parseSkillFile(md));
      } catch (_) {}
    }
    return active;
  }

  List<SkillProfile> _getAllCustomSkills(HumanMetrics m) {
    final customs = <SkillProfile>[];
    for (final md in m.customSkillMarkdowns) {
      try {
        customs.add(_parser.parseSkillFile(md));
      } catch (_) {}
    }
    return customs;
  }

  void _switchToTab(HAPTab tab) {
    final idx = HAPTab.values.indexOf(tab);
    setState(() => _currentTab = tab);
    _pageController.animateToPage(
      idx,
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeInOut,
    );
  }

  void _openCreateSheet(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const _CreateSkillSheet(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final metricsAsync = ref.watch(humanAgentProvider);

    return Scaffold(
      backgroundColor: AppColors.notebookBg,
      body: SafeArea(
        child: Column(
          children: [
            // ── Top app bar ──
            _buildTopBar(),
            // ── Profile panel (animated open/close from top) ──
            AnimatedSize(
              duration: const Duration(milliseconds: 300),
              curve: Curves.easeInOut,
              child: _profileOpen
                  ? _ProfilePanel(
                      onClose: () => setState(() => _profileOpen = false),
                    )
                  : const SizedBox(width: double.infinity, height: 0),
            ),
            // ── Tab bar (notebook style) ──
            _buildNotebookTabBar(),
            // ── Paged content ──
            Expanded(
              child: metricsAsync.when(
                loading: () => Center(
                    child: CircularProgressIndicator(
                        color: _currentTab.color)),
                error: (e, _) => Center(
                    child: Text('Error: $e',
                        style: const TextStyle(fontFamily: 'monospace'))),
                data: (metrics) {
                  if (_isLoading) {
                    return Center(
                        child: CircularProgressIndicator(
                            color: _currentTab.color));
                  }
                  final active = _getActiveSkills(metrics);
                  return PageView.builder(
                    controller: _pageController,
                    onPageChanged: (i) =>
                        setState(() => _currentTab = HAPTab.values[i]),
                    itemCount: HAPTab.values.length,
                    itemBuilder: (ctx, i) {
                      final tab = HAPTab.values[i];
                      if (tab == HAPTab.marketplace) {
                        return _MarketplaceView(
                          skills: _marketplaceSkills,
                          customSkills: _getAllCustomSkills(metrics),
                          metrics: metrics,
                        );
                      }
                      return _TaskPeriodView(
                        tab: tab,
                        activeSkills: active,
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
      floatingActionButton: _currentTab == HAPTab.marketplace
          ? FloatingActionButton.extended(
              backgroundColor: HAPTab.marketplace.color,
              foregroundColor: Colors.white,
              elevation: 4,
              onPressed: () => _openCreateSheet(context),
              icon: const Icon(Icons.add, size: 20),
              label: const Text('NEW SKILL',
                  style: TextStyle(
                      fontFamily: 'monospace',
                      fontWeight: FontWeight.bold,
                      fontSize: 12)),
            )
          : FloatingActionButton(
              backgroundColor: _currentTab.color,
              foregroundColor: Colors.white,
              elevation: 4,
              tooltip: 'Go to Market to manage skills',
              onPressed: () => _switchToTab(HAPTab.marketplace),
              child: const Icon(Icons.storefront_outlined, size: 22),
            ),
    );
  }

  Widget _buildTopBar() {
    return Container(
      height: 54,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration: const BoxDecoration(
        color: AppColors.surface,
        border: Border(bottom: BorderSide(color: AppColors.border)),
      ),
      child: Row(
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 300),
            width: 30,
            height: 30,
            decoration: BoxDecoration(
              color: _currentTab.color,
              borderRadius: BorderRadius.circular(8),
            ),
            child: const Icon(Icons.psychology, color: Colors.white, size: 17),
          ),
          const SizedBox(width: 10),
          const Text(
            'HUMAN AGENT PROTOCOL',
            style: TextStyle(
              fontFamily: 'monospace',
              fontSize: 11,
              fontWeight: FontWeight.bold,
              letterSpacing: 1.2,
              color: AppColors.textPrimary,
            ),
          ),
          const Spacer(),
          // Profile avatar button
          GestureDetector(
            onTap: () => setState(() => _profileOpen = !_profileOpen),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: _profileOpen
                    ? _currentTab.color
                    : AppColors.wisdomBg,
                shape: BoxShape.circle,
                border: Border.all(
                  color: _profileOpen
                      ? _currentTab.color
                      : AppColors.wisdom.withValues(alpha: 0.35),
                  width: 2,
                ),
              ),
              child: Center(
                child: AnimatedDefaultTextStyle(
                  duration: const Duration(milliseconds: 200),
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: _profileOpen ? Colors.white : AppColors.wisdom,
                    fontFamily: 'monospace',
                  ),
                  child: const Text('HA'),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildNotebookTabBar() {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      decoration: BoxDecoration(
        color: AppColors.surface,
        border: Border(
          bottom: BorderSide(color: _currentTab.color, width: 2.5),
        ),
        boxShadow: [
          BoxShadow(
            color: _currentTab.color.withValues(alpha: 0.1),
            blurRadius: 6,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(8, 6, 8, 0),
        child: Row(
          children: HAPTab.values.map((tab) {
            final selected = tab == _currentTab;
            return GestureDetector(
              onTap: () => _switchToTab(tab),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                margin: const EdgeInsets.only(right: 4),
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                decoration: BoxDecoration(
                  color: selected
                      ? tab.color
                      : tab.color.withValues(alpha: 0.07),
                  borderRadius: const BorderRadius.only(
                    topLeft: Radius.circular(8),
                    topRight: Radius.circular(8),
                  ),
                  border: selected
                      ? null
                      : Border(
                          top: BorderSide(
                              color: tab.color.withValues(alpha: 0.35),
                              width: 1),
                          left: BorderSide(
                              color: tab.color.withValues(alpha: 0.35),
                              width: 1),
                          right: BorderSide(
                              color: tab.color.withValues(alpha: 0.35),
                              width: 1),
                        ),
                ),
                child: Text(
                  tab.label,
                  style: TextStyle(
                    color: selected ? Colors.white : tab.color,
                    fontWeight: FontWeight.bold,
                    fontSize: 12,
                    letterSpacing: 0.4,
                    fontFamily: 'monospace',
                  ),
                ),
              ),
            );
          }).toList(),
        ),
      ),
    );
  }
}

// ── Profile panel (glassmorphic, slides from top) ─────────────────────────────

class _ProfilePanel extends ConsumerWidget {
  final VoidCallback onClose;
  const _ProfilePanel({required this.onClose});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final metricsAsync = ref.watch(humanAgentProvider);
    final metrics = metricsAsync.value;
    final degraded =
        metrics != null && metrics.penaltyMultiplier < 1.0;

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: AppColors.surface.withValues(alpha: 0.96),
        border: const Border(bottom: BorderSide(color: AppColors.border)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.08),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: ClipRect(
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // User info row
                Row(
                  children: [
                    Container(
                      width: 50,
                      height: 50,
                      decoration: const BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [AppColors.wisdom, Color(0xFF1D4ED8)],
                        ),
                        shape: BoxShape.circle,
                      ),
                      child: const Center(
                        child: Text(
                          'HA',
                          style: TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                            fontSize: 17,
                            fontFamily: 'monospace',
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Human Agent',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 16,
                              color: AppColors.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 8, vertical: 2),
                            decoration: BoxDecoration(
                              color: degraded
                                  ? AppColors.warningBg
                                  : AppColors.successBg,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              degraded
                                  ? '⚠ DEGRADED — XP penalty ×0.8'
                                  : '✓ SYSTEM OPTIMAL — Full XP',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                                color: degraded
                                    ? AppColors.warning
                                    : AppColors.success,
                                fontFamily: 'monospace',
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.keyboard_arrow_up,
                          color: AppColors.textSecondary),
                      onPressed: onClose,
                      padding: EdgeInsets.zero,
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                // Metric bars (glassmorphic style)
                _GlassMetricBar(
                  label: 'WISDOM',
                  value: metrics?.wisdom ?? 0,
                  color: AppColors.wisdom,
                  icon: Icons.psychology_outlined,
                ),
                const SizedBox(height: 10),
                _GlassMetricBar(
                  label: 'STRENGTH',
                  value: metrics?.strength ?? 0,
                  color: AppColors.strength,
                  icon: Icons.fitness_center_outlined,
                ),
                const SizedBox(height: 10),
                _GlassMetricBar(
                  label: 'ENDURANCE',
                  value: metrics?.endurance ?? 0,
                  color: AppColors.endurance,
                  icon: Icons.bolt_outlined,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _GlassMetricBar extends StatelessWidget {
  final String label;
  final int value;
  final Color color;
  final IconData icon;

  const _GlassMetricBar({
    required this.label,
    required this.value,
    required this.color,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) {
    final progress = (value / 1000.0).clamp(0.0, 1.0);
    return Row(
      children: [
        Icon(icon, color: color, size: 16),
        const SizedBox(width: 8),
        SizedBox(
          width: 78,
          child: Text(
            label,
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.bold,
              color: color,
              fontFamily: 'monospace',
              letterSpacing: 0.6,
            ),
          ),
        ),
        Expanded(
          child: Container(
            height: 10,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(5),
            ),
            child: FractionallySizedBox(
              alignment: Alignment.centerLeft,
              widthFactor: progress,
              child: Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [color, color.withValues(alpha: 0.75)],
                  ),
                  borderRadius: BorderRadius.circular(5),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 10),
        SizedBox(
          width: 38,
          child: Text(
            '$value',
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.bold,
              color: AppColors.textPrimary,
              fontFamily: 'monospace',
            ),
            textAlign: TextAlign.right,
          ),
        ),
      ],
    );
  }
}

// ── Task period view (Daily / Weekly / Monthly / Yearly / No Limit) ───────────

class _TaskPeriodView extends StatelessWidget {
  final HAPTab tab;
  final List<SkillProfile> activeSkills;

  const _TaskPeriodView({
    required this.tab,
    required this.activeSkills,
  });

  @override
  Widget build(BuildContext context) {
    final relevant = activeSkills
        .where((s) =>
            s.tasks.any((t) => tab.scheduleTypes.contains(t.scheduleType)))
        .toList();

    return Stack(
      children: [
        // Notebook background
        Positioned.fill(
          child: CustomPaint(
            painter: _NotebookPainter(
              ruleColor: AppColors.ruleLine,
              marginColor: AppColors.marginLineColor,
            ),
          ),
        ),
        relevant.isEmpty
            ? _EmptyTabState(tab: tab)
            : ListView.builder(
                padding: const EdgeInsets.only(top: 8, bottom: 88),
                itemCount: relevant.length,
                itemBuilder: (ctx, i) => _SkillSection(
                  skill: relevant[i],
                  tab: tab,
                ),
              ),
      ],
    );
  }
}

class _EmptyTabState extends StatelessWidget {
  final HAPTab tab;
  const _EmptyTabState({required this.tab});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(
                color: tab.color.withValues(alpha: 0.1),
                shape: BoxShape.circle,
              ),
              child: Icon(Icons.edit_note_outlined, color: tab.color, size: 36),
            ),
            const SizedBox(height: 18),
            Text(
              'No ${tab.label} Tasks',
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: AppColors.textPrimary,
                fontFamily: 'monospace',
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'Install skills from the Market tab\nor tap + to create your own protocol.',
              style: TextStyle(
                fontSize: 13,
                color: AppColors.textSecondary,
                fontFamily: 'monospace',
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}

// ── Skill section (grouped tasks from one skill) ──────────────────────────────

class _SkillSection extends ConsumerStatefulWidget {
  final SkillProfile skill;
  final HAPTab tab;

  const _SkillSection({
    required this.skill,
    required this.tab,
  });

  @override
  ConsumerState<_SkillSection> createState() => _SkillSectionState();
}

class _SkillSectionState extends ConsumerState<_SkillSection> {
  bool _collapsed = false;

  @override
  Widget build(BuildContext context) {
    final metrics = ref.watch(humanAgentProvider).value;
    if (metrics == null) return const SizedBox.shrink();

    final tasks = widget.skill.tasks
        .where((t) => widget.tab.scheduleTypes.contains(t.scheduleType))
        .toList();
    if (tasks.isEmpty) return const SizedBox.shrink();

    int done = 0, total = 0;
    for (final t in tasks) {
      done += metrics.completedInstanceCount(
        t.id,
        t.repeatCount,
        t.isDaily,
        t.isWeekly,
        isMonthly: t.isMonthly,
        isYearly: t.isYearly,
      );
      total += t.repeatCount;
    }
    final progress = total == 0 ? 0.0 : done / total;
    final allDone = done == total && total > 0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Section header — notebook section divider style
        GestureDetector(
          onTap: () => setState(() => _collapsed = !_collapsed),
          child: Container(
            margin: const EdgeInsets.fromLTRB(0, 14, 16, 4),
            padding: const EdgeInsets.fromLTRB(66, 8, 12, 8),
            decoration: BoxDecoration(
              color: widget.tab.color.withValues(alpha: 0.08),
              borderRadius: const BorderRadius.horizontal(
                  right: Radius.circular(24)),
              border: Border(
                left: BorderSide(color: widget.tab.color, width: 3),
              ),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.skill.title.toUpperCase(),
                        style: TextStyle(
                          fontFamily: 'monospace',
                          fontWeight: FontWeight.bold,
                          fontSize: 11,
                          color: widget.tab.color,
                          letterSpacing: 1.0,
                        ),
                      ),
                      if (total > 0)
                        Text(
                          allDone ? 'All done!' : '$done of $total complete',
                          style: TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 10,
                            color: allDone
                                ? AppColors.success
                                : AppColors.textMuted,
                          ),
                        ),
                    ],
                  ),
                ),
                if (total > 0) ...[
                  SizedBox(
                    width: 26,
                    height: 26,
                    child: CircularProgressIndicator(
                      value: progress,
                      strokeWidth: 3,
                      backgroundColor:
                          widget.tab.color.withValues(alpha: 0.15),
                      valueColor: AlwaysStoppedAnimation(
                          allDone ? AppColors.success : widget.tab.color),
                    ),
                  ),
                  const SizedBox(width: 6),
                ],
                // Export icon
                GestureDetector(
                  onTap: () => exportSkillToFile(context, widget.skill),
                  child: Tooltip(
                    message: 'Export to .md file',
                    child: Icon(
                      Icons.upload_file_outlined,
                      color: widget.tab.color.withValues(alpha: 0.65),
                      size: 18,
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Icon(
                  _collapsed ? Icons.expand_more : Icons.expand_less,
                  color: widget.tab.color.withValues(alpha: 0.7),
                  size: 18,
                ),
              ],
            ),
          ),
        ),
        // Task rows
        if (!_collapsed)
          ...tasks.expand((task) {
            final rows = <Widget>[];
            for (int inst = 1; inst <= task.repeatCount; inst++) {
              final key =
                  task.repeatCount == 1 ? task.id : '${task.id}_inst_$inst';
              final isCompleted = metrics.checkIsTaskValidlyComplete(
                key,
                task.isDaily,
                task.isWeekly,
                isMonthly: task.isMonthly,
                isYearly: task.isYearly,
              );

              final totalTarget = widget.skill.totalWisdom +
                  widget.skill.totalStrength +
                  widget.skill.totalEndurance;
              final int wGain, sGain, eGain;
              if (totalTarget == 0) {
                wGain = task.points;
                sGain = 0;
                eGain = 0;
              } else {
                wGain = (task.points * widget.skill.totalWisdom / totalTarget)
                    .round();
                sGain =
                    (task.points * widget.skill.totalStrength / totalTarget)
                        .round();
                eGain =
                    (task.points * widget.skill.totalEndurance / totalTarget)
                        .round();
              }

              rows.add(_NotebookTaskRow(
                task: task,
                taskKey: key,
                instanceIndex: task.repeatCount > 1 ? inst : null,
                isCompleted: isCompleted,
                accentColor: widget.tab.color,
                onToggle: () => ref
                    .read(humanAgentProvider.notifier)
                    .toggleTaskCompletion(key, isCompleted, wGain, sGain, eGain),
              ));
            }
            return rows;
          }),
        Container(
            height: 1, color: AppColors.ruleLine, margin: const EdgeInsets.only(left: 58)),
      ],
    );
  }
}

// ── Notebook task row ─────────────────────────────────────────────────────────

class _NotebookTaskRow extends ConsumerStatefulWidget {
  final SkillTask task;
  final String taskKey;
  final int? instanceIndex;
  final bool isCompleted;
  final Color accentColor;
  final VoidCallback onToggle;

  const _NotebookTaskRow({
    required this.task,
    required this.taskKey,
    this.instanceIndex,
    required this.isCompleted,
    required this.accentColor,
    required this.onToggle,
  });

  @override
  ConsumerState<_NotebookTaskRow> createState() => _NotebookTaskRowState();
}

class _NotebookTaskRowState extends ConsumerState<_NotebookTaskRow> {
  bool _expanded = false;

  String get _instanceLabel {
    if (widget.instanceIndex == null) return '';
    return widget.task.isWeekly
        ? ' · Session ${widget.instanceIndex}'
        : ' · Rep ${widget.instanceIndex}';
  }

  Future<void> _editDueTime(BuildContext context) async {
    final metrics = ref.read(humanAgentProvider).value;
    final current = metrics?.effectiveDueTime(widget.taskKey, widget.task.dueTime);
    TimeOfDay initial = TimeOfDay.now();
    if (current != null) {
      final parts = current.split(':');
      initial = TimeOfDay(
        hour: int.tryParse(parts[0]) ?? TimeOfDay.now().hour,
        minute: int.tryParse(parts.length > 1 ? parts[1] : '0') ?? 0,
      );
    }
    final picked = await showTimePicker(context: context, initialTime: initial);
    if (picked != null && context.mounted) {
      final formatted =
          '${picked.hour.toString().padLeft(2, '0')}:${picked.minute.toString().padLeft(2, '0')}';
      await ref
          .read(humanAgentProvider.notifier)
          .setTaskDueTime(widget.taskKey, formatted);
    }
  }

  void _postpone(BuildContext context) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: const Text('Task postponed to tomorrow.',
            style: TextStyle(fontFamily: 'monospace')),
        backgroundColor: AppColors.warning,
        behavior: SnackBarBehavior.floating,
        action: SnackBarAction(
          label: 'Undo',
          textColor: Colors.white,
          onPressed: () {},
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final metrics = ref.watch(humanAgentProvider).value;
    final effectiveDue =
        metrics?.effectiveDueTime(widget.taskKey, widget.task.dueTime);

    return Column(
      children: [
        InkWell(
          onTap: widget.onToggle,
          onLongPress: () => setState(() => _expanded = !_expanded),
          splashColor: widget.accentColor.withValues(alpha: 0.08),
          highlightColor: widget.accentColor.withValues(alpha: 0.04),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 13),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                const SizedBox(width: 6),
                // Animated checkbox
                GestureDetector(
                  onTap: widget.onToggle,
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    width: 24,
                    height: 24,
                    decoration: BoxDecoration(
                      color: widget.isCompleted
                          ? widget.accentColor
                          : Colors.transparent,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: widget.isCompleted
                            ? widget.accentColor
                            : AppColors.borderStrong,
                        width: 2,
                      ),
                    ),
                    child: widget.isCompleted
                        ? const Icon(Icons.check, color: Colors.white, size: 14)
                        : null,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${widget.task.title}$_instanceLabel',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w500,
                          color: widget.isCompleted
                              ? AppColors.textMuted
                              : AppColors.textPrimary,
                          decoration: widget.isCompleted
                              ? TextDecoration.lineThrough
                              : null,
                          decorationColor: AppColors.textMuted,
                        ),
                      ),
                      const SizedBox(height: 5),
                      Row(
                        children: [
                          if (effectiveDue != null) ...[
                            _TimeBadge(
                              time: effectiveDue,
                              isCompleted: widget.isCompleted,
                            ),
                            const SizedBox(width: 6),
                          ],
                          // Sub-task count badge
                          if (widget.task.hasSubTasks) ...[
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: widget.accentColor.withValues(alpha: 0.08),
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Text(
                                '${widget.task.subTasks.length} sub-tasks',
                                style: TextStyle(
                                  fontSize: 10,
                                  color: widget.accentColor,
                                  fontFamily: 'monospace',
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                          ],
                          // XP badge
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 7, vertical: 2),
                            decoration: BoxDecoration(
                              color: widget.isCompleted
                                  ? widget.accentColor.withValues(alpha: 0.1)
                                  : AppColors.surfaceSubtle,
                              borderRadius: BorderRadius.circular(4),
                              border: Border.all(
                                color: widget.isCompleted
                                    ? widget.accentColor.withValues(alpha: 0.3)
                                    : AppColors.border,
                              ),
                            ),
                            child: Text(
                              widget.isCompleted
                                  ? '✓ +${widget.task.points} XP'
                                  : '+${widget.task.points} XP',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                                color: widget.isCompleted
                                    ? widget.accentColor
                                    : AppColors.textSecondary,
                                fontFamily: 'monospace',
                              ),
                            ),
                          ),
                          const Spacer(),
                          // Expand toggle (rich content indicator)
                          if (widget.task.hasRichContent || true)
                            Icon(
                              _expanded ? Icons.expand_less : Icons.expand_more,
                              size: 18,
                              color: _expanded
                                  ? widget.accentColor
                                  : AppColors.textMuted,
                            ),
                          if (effectiveDue != null && !widget.isCompleted) ...[
                            const SizedBox(width: 6),
                            GestureDetector(
                              onTap: () => launchCalendarUrl(widget.task),
                              child: Icon(Icons.event_outlined,
                                  size: 16,
                                  color: widget.accentColor
                                      .withValues(alpha: 0.7)),
                            ),
                          ],
                          const SizedBox(width: 4),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        // ── Expanded rich content panel ──────────────────────────────────────
        AnimatedSize(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeInOut,
          child: _expanded
              ? Container(
                  margin: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                        color: widget.accentColor.withValues(alpha: 0.2)),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.04),
                        blurRadius: 8,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Description text
                      if (widget.task.description != null) ...[
                        Padding(
                          padding: const EdgeInsets.fromLTRB(14, 14, 14, 0),
                          child: Text(
                            widget.task.description!,
                            style: const TextStyle(
                              fontSize: 13,
                              color: AppColors.textSecondary,
                              height: 1.55,
                            ),
                          ),
                        ),
                      ],
                      // Media: images & videos
                      if (widget.task.mediaUrls.isNotEmpty) ...[
                        const SizedBox(height: 10),
                        ...widget.task.mediaUrls
                            .map((url) => _RichMediaBlock(url: url)),
                      ],
                      // Sub-tasks
                      if (widget.task.hasSubTasks) ...[
                        Padding(
                          padding: const EdgeInsets.fromLTRB(14, 12, 14, 4),
                          child: Row(children: [
                            Icon(Icons.subdirectory_arrow_right,
                                size: 14,
                                color: widget.accentColor
                                    .withValues(alpha: 0.7)),
                            const SizedBox(width: 6),
                            Text(
                              'SUB-TASKS',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                                color: widget.accentColor,
                                fontFamily: 'monospace',
                                letterSpacing: 0.8,
                              ),
                            ),
                          ]),
                        ),
                        ...widget.task.subTasks.asMap().entries.map((e) {
                          final sub = e.value;
                          final isSubCompleted = metrics
                                  ?.checkIsTaskValidlyComplete(
                                    sub.id,
                                    widget.task.isDaily,
                                    widget.task.isWeekly,
                                    isMonthly: widget.task.isMonthly,
                                    isYearly: widget.task.isYearly,
                                  ) ??
                              false;
                          return _SubTaskRow(
                            subTask: sub,
                            isCompleted: isSubCompleted,
                            accentColor: widget.accentColor,
                            onToggle: () => ref
                                .read(humanAgentProvider.notifier)
                                .toggleTaskCompletion(
                                  sub.id,
                                  isSubCompleted,
                                  sub.points,
                                  0,
                                  0,
                                ),
                          );
                        }),
                      ],
                      // Action bar: edit due time / postpone / calendar
                      Container(
                        padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
                        decoration: BoxDecoration(
                          color: AppColors.surfaceSubtle,
                          borderRadius: const BorderRadius.vertical(
                              bottom: Radius.circular(12)),
                        ),
                        child: Row(
                          children: [
                            // Edit due time
                            _ActionChip(
                              icon: Icons.access_time,
                              label: effectiveDue != null
                                  ? 'Due: $effectiveDue'
                                  : 'Set due time',
                              color: widget.accentColor,
                              onTap: () => _editDueTime(context),
                            ),
                            const SizedBox(width: 8),
                            // Postpone
                            _ActionChip(
                              icon: Icons.update,
                              label: 'Postpone',
                              color: AppColors.warning,
                              onTap: () => _postpone(context),
                            ),
                            if (effectiveDue != null &&
                                !widget.isCompleted) ...[
                              const Spacer(),
                              _ActionChip(
                                icon: Icons.calendar_today,
                                label: 'Calendar',
                                color: AppColors.textSecondary,
                                onTap: () => launchCalendarUrl(widget.task),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                )
              : const SizedBox(width: double.infinity, height: 0),
        ),
      ],
    );
  }

}

// ── Sub-task row ──────────────────────────────────────────────────────────────

class _SubTaskRow extends StatelessWidget {
  final SkillTask subTask;
  final bool isCompleted;
  final Color accentColor;
  final VoidCallback onToggle;

  const _SubTaskRow({
    required this.subTask,
    required this.isCompleted,
    required this.accentColor,
    required this.onToggle,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onToggle,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        child: Row(
          children: [
            const SizedBox(width: 8),
            // Smaller sub-task checkbox (square)
            GestureDetector(
              onTap: onToggle,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                width: 18,
                height: 18,
                decoration: BoxDecoration(
                  color: isCompleted ? accentColor : Colors.transparent,
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(
                    color:
                        isCompleted ? accentColor : AppColors.borderStrong,
                    width: 1.5,
                  ),
                ),
                child: isCompleted
                    ? const Icon(Icons.check, color: Colors.white, size: 11)
                    : null,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                subTask.title,
                style: TextStyle(
                  fontSize: 13,
                  color:
                      isCompleted ? AppColors.textMuted : AppColors.textPrimary,
                  decoration:
                      isCompleted ? TextDecoration.lineThrough : null,
                  decorationColor: AppColors.textMuted,
                ),
              ),
            ),
            Container(
              padding:
                  const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: isCompleted
                    ? accentColor.withValues(alpha: 0.1)
                    : AppColors.surfaceSubtle,
                borderRadius: BorderRadius.circular(4),
              ),
              child: Text(
                '+${subTask.points} XP',
                style: TextStyle(
                  fontSize: 10,
                  fontFamily: 'monospace',
                  fontWeight: FontWeight.bold,
                  color:
                      isCompleted ? accentColor : AppColors.textMuted,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Rich media block (image / video) ─────────────────────────────────────────

class _RichMediaBlock extends StatelessWidget {
  final String url; // "image:https://..." or "video:https://..."
  const _RichMediaBlock({required this.url});

  @override
  Widget build(BuildContext context) {
    final isVideo = url.startsWith('video:');
    final rawUrl = url.substring(isVideo ? 6 : 6); // strip "image:" / "video:"

    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 8, 14, 0),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: isVideo
            ? _VideoThumbnail(videoUrl: rawUrl)
            : Image.network(
                rawUrl,
                height: 160,
                width: double.infinity,
                fit: BoxFit.cover,
                loadingBuilder: (ctx, child, progress) => progress == null
                    ? child
                    : Container(
                        height: 160,
                        color: AppColors.surfaceSubtle,
                        child: Center(
                          child: CircularProgressIndicator(
                            value: progress.expectedTotalBytes != null
                                ? progress.cumulativeBytesLoaded /
                                    progress.expectedTotalBytes!
                                : null,
                            strokeWidth: 2,
                          ),
                        ),
                      ),
                errorBuilder: (ctx, err, stack) => Container(
                  height: 100,
                  color: AppColors.surfaceSubtle,
                  child: const Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.broken_image_outlined,
                            color: AppColors.textMuted, size: 28),
                        SizedBox(height: 4),
                        Text('Image unavailable',
                            style: TextStyle(
                                fontSize: 11, color: AppColors.textMuted)),
                      ],
                    ),
                  ),
                ),
              ),
      ),
    );
  }
}

class _VideoThumbnail extends StatelessWidget {
  final String videoUrl;
  const _VideoThumbnail({required this.videoUrl});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () async {
        final uri = Uri.tryParse(videoUrl);
        if (uri != null && await canLaunchUrl(uri)) {
          await launchUrl(uri, mode: LaunchMode.externalApplication);
        }
      },
      child: Container(
        height: 120,
        color: const Color(0xFF1A1A2E),
        child: Stack(
          alignment: Alignment.center,
          children: [
            // Simulated thumbnail
            Positioned.fill(
              child: Opacity(
                opacity: 0.4,
                child: Image.network(
                  'https://picsum.photos/seed/${videoUrl.hashCode}/400/120',
                  fit: BoxFit.cover,
                  errorBuilder: (context, error, stack) => Container(
                      color: const Color(0xFF1A1A2E)),
                ),
              ),
            ),
            Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.9),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.play_arrow_rounded,
                  color: Color(0xFF1A1A2E), size: 30),
            ),
            Positioned(
              bottom: 8,
              left: 12,
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.6),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: const Text('VIDEO · tap to open',
                    style: TextStyle(
                        color: Colors.white,
                        fontSize: 10,
                        fontFamily: 'monospace')),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Action chip ───────────────────────────────────────────────────────────────

class _ActionChip extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  const _ActionChip(
      {required this.icon,
      required this.label,
      required this.color,
      required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: color.withValues(alpha: 0.25)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 13, color: color),
            const SizedBox(width: 5),
            Text(
              label,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.bold,
                color: color,
                fontFamily: 'monospace',
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Time badge ────────────────────────────────────────────────────────────────

class _TimeBadge extends StatelessWidget {
  final String time;
  final bool isCompleted;
  const _TimeBadge({required this.time, required this.isCompleted});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: AppColors.warningBg,
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: AppColors.warning.withValues(alpha: 0.3)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.schedule_outlined,
              size: 10,
              color: isCompleted ? AppColors.textMuted : AppColors.warning),
          const SizedBox(width: 3),
          Text(
            time,
            style: TextStyle(
              fontFamily: 'monospace',
              fontSize: 10,
              fontWeight: FontWeight.bold,
              color: isCompleted ? AppColors.textMuted : AppColors.warning,
            ),
          ),
        ],
      ),
    );
  }
}

// ── Marketplace view ──────────────────────────────────────────────────────────

class _MarketplaceView extends ConsumerWidget {
  final List<SkillProfile> skills;
  final List<SkillProfile> customSkills;
  final HumanMetrics metrics;

  const _MarketplaceView({
    required this.skills,
    required this.customSkills,
    required this.metrics,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Stack(
      children: [
        Positioned.fill(
          child: CustomPaint(
            painter: _NotebookPainter(
              ruleColor: AppColors.ruleLine,
              marginColor: AppColors.marginLineColor,
            ),
          ),
        ),
        ListView.separated(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 88),
          itemCount: 1 + skills.length + (customSkills.isNotEmpty ? 1 + customSkills.length : 0),
          separatorBuilder: (context, index) => const SizedBox(height: 12),
          itemBuilder: (ctx, i) {
            // ── Marketplace header + import button ──
            if (i == 0) {
              return Padding(
                padding: const EdgeInsets.only(bottom: 6, left: 44, right: 4),
                child: Row(
                  children: [
                    Text(
                      'SKILL MARKETPLACE',
                      style: TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: HAPTab.marketplace.color,
                        letterSpacing: 1.5,
                      ),
                    ),
                    const Spacer(),
                    GestureDetector(
                      onTap: () => importSkillFromFile(ctx, ref),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 5),
                        decoration: BoxDecoration(
                          color: HAPTab.marketplace.color.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                              color: HAPTab.marketplace.color.withValues(alpha: 0.3)),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.download_outlined,
                                size: 13, color: HAPTab.marketplace.color),
                            const SizedBox(width: 5),
                            Text(
                              'IMPORT',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                                fontFamily: 'monospace',
                                color: HAPTab.marketplace.color,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              );
            }
            // ── Built-in skills (indices 1..skills.length) ──
            if (i <= skills.length) {
              final skill = skills[i - 1];
              final installed = metrics.activeSkills.contains(skill.id);
              return _SkillMarketCard(
                skill: skill,
                isInstalled: installed,
                onToggle: installed
                    ? () => ref.read(humanAgentProvider.notifier).uninstallSkill(skill.id)
                    : () => ref.read(humanAgentProvider.notifier).installSkill(skill.id),
              );
            }
            // ── "MY PROTOCOLS" section header ──
            if (i == skills.length + 1) {
              return Padding(
                padding: const EdgeInsets.only(top: 8, bottom: 4, left: 44, right: 4),
                child: Row(children: [
                  Text(
                    'MY PROTOCOLS',
                    style: TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: HAPTab.marketplace.color,
                      letterSpacing: 1.5,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                    decoration: BoxDecoration(
                      color: HAPTab.marketplace.color.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      '${customSkills.length}',
                      style: TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                        color: HAPTab.marketplace.color,
                      ),
                    ),
                  ),
                ]),
              );
            }
            // ── Custom skill cards ──
            final customIdx = i - skills.length - 2;
            final skill = customSkills[customIdx];
            return _SkillMarketCard(
              skill: skill,
              isInstalled: true, // custom skills are always active
              onToggle: () {},
              onDelete: () => ref.read(humanAgentProvider.notifier).removeCustomSkill(skill.id),
            );
          },
        ),
      ],
    );
  }
}

/// Compact card — tap to open detail sheet.
class _SkillMarketCard extends StatelessWidget {
  final SkillProfile skill;
  final bool isInstalled;
  final VoidCallback onToggle;
  final VoidCallback? onDelete; // non-null → custom skill, show delete option

  const _SkillMarketCard({
    required this.skill,
    required this.isInstalled,
    required this.onToggle,
    this.onDelete,
  });

  Color get _accent {
    if (skill.totalStrength > 0 && skill.totalWisdom == 0) {
      return AppColors.strength;
    }
    if (skill.totalEndurance > 0 &&
        skill.totalWisdom == 0 &&
        skill.totalStrength == 0) {
      return AppColors.endurance;
    }
    return AppColors.wisdom;
  }

  @override
  Widget build(BuildContext context) {
    final color = _accent;
    return GestureDetector(
      onTap: () => showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.transparent,
        builder: (_) => _SkillDetailSheet(
            skill: skill,
            isInstalled: isInstalled,
            onToggle: onToggle,
            onDelete: onDelete),
      ),
      child: Container(
        decoration: BoxDecoration(
          color: AppColors.paperBg,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
              color: isInstalled
                  ? color.withValues(alpha: 0.4)
                  : AppColors.border),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.04),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Row(
          children: [
            // Left color strip
            Container(
              width: 5,
              height: 72,
              decoration: BoxDecoration(
                color: color,
                borderRadius: const BorderRadius.horizontal(
                    left: Radius.circular(12)),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            skill.title,
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 15,
                              color: AppColors.textPrimary,
                            ),
                          ),
                        ),
                        if (isInstalled)
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 8, vertical: 3),
                            margin: const EdgeInsets.only(right: 8),
                            decoration: BoxDecoration(
                              color: color.withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              'ACTIVE',
                              style: TextStyle(
                                fontSize: 9,
                                fontWeight: FontWeight.bold,
                                color: color,
                                fontFamily: 'monospace',
                              ),
                            ),
                          ),
                        Icon(Icons.chevron_right,
                            color: AppColors.textMuted, size: 18),
                        const SizedBox(width: 8),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        if (skill.totalWisdom > 0)
                          _SmallBadge('+${skill.totalWisdom} WIS',
                              AppColors.wisdom),
                        if (skill.totalStrength > 0)
                          _SmallBadge('+${skill.totalStrength} STR',
                              AppColors.strength),
                        if (skill.totalEndurance > 0)
                          _SmallBadge('+${skill.totalEndurance} END',
                              AppColors.endurance),
                        const Spacer(),
                        Text(
                          '${skill.tasks.length} tasks',
                          style: const TextStyle(
                              fontSize: 11,
                              color: AppColors.textMuted,
                              fontFamily: 'monospace'),
                        ),
                        const SizedBox(width: 8),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Skill detail sheet ────────────────────────────────────────────────────────

class _SkillDetailSheet extends StatelessWidget {
  final SkillProfile skill;
  final bool isInstalled;
  final VoidCallback onToggle;
  final VoidCallback? onDelete; // non-null → custom skill

  const _SkillDetailSheet({
    required this.skill,
    required this.isInstalled,
    required this.onToggle,
    this.onDelete,
  });

  Color get _accent {
    if (skill.totalStrength > 0 && skill.totalWisdom == 0) {
      return AppColors.strength;
    }
    if (skill.totalEndurance > 0 &&
        skill.totalWisdom == 0 &&
        skill.totalStrength == 0) {
      return AppColors.endurance;
    }
    return AppColors.wisdom;
  }

  @override
  Widget build(BuildContext context) {
    final color = _accent;
    return DraggableScrollableSheet(
      initialChildSize: 0.82,
      minChildSize: 0.45,
      maxChildSize: 0.97,
      builder: (ctx, scrollCtrl) {
        return Container(
          decoration: const BoxDecoration(
            color: AppColors.paperBg,
            borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
          ),
          child: Column(
            children: [
              // Handle
              const SizedBox(height: 10),
              Container(
                width: 38,
                height: 4,
                decoration: BoxDecoration(
                    color: AppColors.borderStrong,
                    borderRadius: BorderRadius.circular(2)),
              ),
              const SizedBox(height: 2),
              // Scrollable detail content
              Expanded(
                child: ListView(
                  controller: scrollCtrl,
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
                  children: [
                    // Color accent + title
                    Container(
                      height: 4,
                      decoration: BoxDecoration(
                        color: color,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            skill.title,
                            style: const TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.bold,
                              color: AppColors.textPrimary,
                            ),
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.close,
                              color: AppColors.textSecondary),
                          onPressed: () => Navigator.pop(ctx),
                        ),
                      ],
                    ),
                    if (skill.description.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Text(
                        skill.description,
                        style: const TextStyle(
                          fontSize: 14,
                          color: AppColors.textSecondary,
                          height: 1.55,
                        ),
                      ),
                    ],
                    const SizedBox(height: 14),
                    // Tags
                    if (skill.tags.isNotEmpty)
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: skill.tags
                            .map((t) => Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 10, vertical: 4),
                                  decoration: BoxDecoration(
                                    color: color.withValues(alpha: 0.08),
                                    borderRadius: BorderRadius.circular(20),
                                    border: Border.all(
                                        color:
                                            color.withValues(alpha: 0.2)),
                                  ),
                                  child: Text(t,
                                      style: TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.bold,
                                          color: color,
                                          fontFamily: 'monospace')),
                                ))
                            .toList(),
                      ),
                    const SizedBox(height: 16),
                    // Reward badges
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: color.withValues(alpha: 0.05),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                            color: color.withValues(alpha: 0.15)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('ATTRIBUTE REWARDS',
                              style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                  color: color,
                                  fontFamily: 'monospace',
                                  letterSpacing: 0.8)),
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              if (skill.totalWisdom > 0)
                                _SmallBadge('+${skill.totalWisdom} WIS',
                                    AppColors.wisdom),
                              if (skill.totalStrength > 0)
                                _SmallBadge('+${skill.totalStrength} STR',
                                    AppColors.strength),
                              if (skill.totalEndurance > 0)
                                _SmallBadge('+${skill.totalEndurance} END',
                                    AppColors.endurance),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),
                    // Task list (read-only)
                    Text(
                      'TASK LIST  ·  ${skill.tasks.length} tasks',
                      style: const TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                          color: AppColors.textSecondary,
                          fontFamily: 'monospace',
                          letterSpacing: 1.0),
                    ),
                    const SizedBox(height: 8),
                    ...skill.tasks.map((task) =>
                        _PreviewTaskRow(task: task, accentColor: color)),
                    const SizedBox(height: 24),
                    // Export button (always available)
                    SizedBox(
                      width: double.infinity,
                      height: 44,
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: color,
                          side: BorderSide(color: color.withValues(alpha: 0.4)),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10)),
                        ),
                        onPressed: () => exportSkillToFile(ctx, skill),
                        icon: const Icon(Icons.upload_file_outlined, size: 16),
                        label: const Text('EXPORT TO FILE',
                            style: TextStyle(
                                fontFamily: 'monospace',
                                fontWeight: FontWeight.bold,
                                fontSize: 13)),
                      ),
                    ),
                    // Delete button — custom skills only
                    if (onDelete != null) ...[
                      const SizedBox(height: 10),
                      SizedBox(
                        width: double.infinity,
                        height: 44,
                        child: OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.strength,
                            side: BorderSide(
                                color: AppColors.strength.withValues(alpha: 0.4)),
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10)),
                          ),
                          onPressed: () {
                            onDelete!();
                            Navigator.pop(ctx);
                          },
                          icon: const Icon(Icons.delete_outline, size: 16),
                          label: const Text('DELETE SKILL',
                              style: TextStyle(
                                  fontFamily: 'monospace',
                                  fontWeight: FontWeight.bold,
                                  fontSize: 13)),
                        ),
                      ),
                    ],
                    // ADD / REMOVE button — built-in skills only
                    if (onDelete == null) ...[
                      const SizedBox(height: 10),
                      SizedBox(
                        width: double.infinity,
                        height: 52,
                        child: isInstalled
                            ? OutlinedButton.icon(
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: AppColors.textSecondary,
                                  side: const BorderSide(
                                      color: AppColors.borderStrong),
                                  shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(10)),
                                ),
                                onPressed: () {
                                  onToggle();
                                  Navigator.pop(ctx);
                                },
                                icon: const Icon(Icons.remove_circle_outline,
                                    size: 16),
                                label: const Text('REMOVE SKILL',
                                    style: TextStyle(
                                        fontFamily: 'monospace',
                                        fontWeight: FontWeight.bold,
                                        fontSize: 13)),
                              )
                            : ElevatedButton.icon(
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: color,
                                  foregroundColor: Colors.white,
                                  elevation: 0,
                                  shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(10)),
                                ),
                                onPressed: () {
                                  onToggle();
                                  Navigator.pop(ctx);
                                },
                                icon: const Icon(Icons.add_circle_outline,
                                    size: 16),
                                label: const Text('ADD SKILL',
                                    style: TextStyle(
                                        fontFamily: 'monospace',
                                        fontWeight: FontWeight.bold,
                                        fontSize: 13)),
                              ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

// ── Preview task row (market detail — expandable, read-only) ──────────────────

class _PreviewTaskRow extends StatefulWidget {
  final SkillTask task;
  final Color accentColor;
  const _PreviewTaskRow({required this.task, required this.accentColor});

  @override
  State<_PreviewTaskRow> createState() => _PreviewTaskRowState();
}

class _PreviewTaskRowState extends State<_PreviewTaskRow> {
  bool _expanded = false;

  bool get _hasDetails =>
      widget.task.description != null ||
      widget.task.mediaUrls.isNotEmpty ||
      widget.task.hasSubTasks;

  @override
  Widget build(BuildContext context) {
    final task = widget.task;
    final color = widget.accentColor;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Task header row
        GestureDetector(
          onTap: _hasDetails ? () => setState(() => _expanded = !_expanded) : null,
          child: Container(
            margin: const EdgeInsets.only(bottom: 6),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: _expanded
                    ? color.withValues(alpha: 0.35)
                    : AppColors.border,
              ),
            ),
            child: Row(
              children: [
                Container(
                  width: 6,
                  height: 6,
                  decoration: BoxDecoration(color: color, shape: BoxShape.circle),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        task.title,
                        style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                            color: AppColors.textPrimary),
                      ),
                      if (_hasDetails && !_expanded)
                        Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Text(
                            [
                              if (task.description != null) 'desc',
                              if (task.mediaUrls.isNotEmpty)
                                '${task.mediaUrls.length} media',
                              if (task.hasSubTasks)
                                '${task.subTasks.length} sub-tasks',
                            ].join(' · '),
                            style: const TextStyle(
                                fontSize: 10,
                                color: AppColors.textMuted,
                                fontFamily: 'monospace'),
                          ),
                        ),
                    ],
                  ),
                ),
                _ScheduleBadge(task.scheduleType),
                const SizedBox(width: 8),
                Text(
                  '+${task.points} XP',
                  style: TextStyle(
                      fontSize: 11,
                      fontFamily: 'monospace',
                      fontWeight: FontWeight.bold,
                      color: color),
                ),
                if (_hasDetails) ...[
                  const SizedBox(width: 4),
                  Icon(
                    _expanded ? Icons.expand_less : Icons.expand_more,
                    size: 16,
                    color: _expanded ? color : AppColors.textMuted,
                  ),
                ],
              ],
            ),
          ),
        ),
        // Expanded rich content
        AnimatedSize(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeInOut,
          child: _expanded
              ? Container(
                  margin: const EdgeInsets.only(left: 14, right: 0, bottom: 8),
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.04),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: color.withValues(alpha: 0.12)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (task.description != null)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(14, 12, 14, 0),
                          child: Text(
                            task.description!,
                            style: const TextStyle(
                              fontSize: 13,
                              color: AppColors.textSecondary,
                              height: 1.55,
                            ),
                          ),
                        ),
                      if (task.mediaUrls.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        ...task.mediaUrls.map((url) => _RichMediaBlock(url: url)),
                      ],
                      if (task.hasSubTasks) ...[
                        Padding(
                          padding: const EdgeInsets.fromLTRB(14, 12, 14, 4),
                          child: Text(
                            'SUB-TASKS',
                            style: TextStyle(
                              fontSize: 9,
                              fontWeight: FontWeight.bold,
                              color: color,
                              fontFamily: 'monospace',
                              letterSpacing: 0.8,
                            ),
                          ),
                        ),
                        ...task.subTasks.map((sub) => Padding(
                              padding:
                                  const EdgeInsets.fromLTRB(14, 5, 14, 5),
                              child: Row(
                                children: [
                                  Container(
                                    width: 13,
                                    height: 13,
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(3),
                                      border: Border.all(
                                        color: color.withValues(alpha: 0.45),
                                        width: 1.5,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 9),
                                  Expanded(
                                    child: Text(
                                      sub.title,
                                      style: const TextStyle(
                                          fontSize: 12,
                                          color: AppColors.textSecondary),
                                    ),
                                  ),
                                  Text(
                                    '+${sub.points} XP',
                                    style: TextStyle(
                                      fontSize: 10,
                                      fontFamily: 'monospace',
                                      color: color.withValues(alpha: 0.7),
                                    ),
                                  ),
                                ],
                              ),
                            )),
                      ],
                      const SizedBox(height: 10),
                    ],
                  ),
                )
              : const SizedBox(width: double.infinity, height: 0),
        ),
      ],
    );
  }
}

// ── Schedule badge ─────────────────────────────────────────────────────────────

class _ScheduleBadge extends StatelessWidget {
  final String scheduleType;
  const _ScheduleBadge(this.scheduleType);

  @override
  Widget build(BuildContext context) {
    Color c;
    switch (scheduleType) {
      case 'daily':
        c = HAPTab.daily.color;
        break;
      case 'weekly':
        c = HAPTab.weekly.color;
        break;
      case 'monthly':
        c = HAPTab.monthly.color;
        break;
      case 'yearly':
        c = HAPTab.yearly.color;
        break;
      default:
        c = HAPTab.noLimit.color;
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: c.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        scheduleType.toUpperCase(),
        style: TextStyle(
            fontSize: 9,
            fontWeight: FontWeight.bold,
            color: c,
            fontFamily: 'monospace'),
      ),
    );
  }
}

class _SmallBadge extends StatelessWidget {
  final String label;
  final Color color;
  const _SmallBadge(this.label, this.color);

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(right: 6),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.bold,
          color: color,
          fontFamily: 'monospace',
        ),
      ),
    );
  }
}

// ── Create Skill Sheet ────────────────────────────────────────────────────────

class _TaskFormData {
  String title = '';
  String scheduleType = 'once';
  int points = 5;
  int repeatCount = 1;
  String? dueTime; // used when repeatCount == 1
  Map<int, String> instanceDueTimes = {}; // 1-based index -> HH:MM (multi-rep)
  List<int> weekdays = []; // 1=Mon..7=Sun for weekly tasks
}

class _CreateSkillSheet extends ConsumerStatefulWidget {
  const _CreateSkillSheet();

  @override
  ConsumerState<_CreateSkillSheet> createState() => _CreateSkillSheetState();
}

class _CreateSkillSheetState extends ConsumerState<_CreateSkillSheet> {
  final _titleCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  final _tagInputCtrl = TextEditingController();
  int _wisdomReward = 0;
  int _strengthReward = 0;
  int _enduranceReward = 0;
  final List<String> _tags = ['Custom'];
  final List<_TaskFormData> _tasks = [];

  static const _pointOptions = [1, 3, 5, 10, 15, 20];
  static const _scheduleOptions = [
    ('once', 'ONE-OFF'),
    ('daily', 'DAILY'),
    ('weekly', 'WEEKLY'),
    ('monthly', 'MONTHLY'),
    ('yearly', 'YEARLY'),
  ];
  static const _weekdayLabels = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];

  @override
  void dispose() {
    _titleCtrl.dispose();
    _descCtrl.dispose();
    _tagInputCtrl.dispose();
    super.dispose();
  }

  void _save() {
    if (_titleCtrl.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Protocol name is required')),
      );
      return;
    }
    final valid = _tasks.where((t) => t.title.trim().isNotEmpty).toList();
    if (valid.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Add at least one task')),
      );
      return;
    }
    final id = 'custom_${DateTime.now().millisecondsSinceEpoch}';
    final tagsYaml = _tags.isEmpty
        ? '  - Custom'
        : _tags.map((t) => '  - $t').join('\n');
    final tasksMarkdown = valid.map((t) {
      var line =
          '- [ ] ${t.title.trim()} {points:${t.points}, type:${t.scheduleType}';
      if (t.repeatCount > 1) line += ', repeat:${t.repeatCount}';
      // Per-rep due times for multi-rep daily
      if (t.repeatCount > 1 && t.instanceDueTimes.isNotEmpty) {
        final times = List.generate(t.repeatCount,
            (i) => t.instanceDueTimes[i + 1] ?? '').where((s) => s.isNotEmpty);
        if (times.isNotEmpty) line += ', dues:[${times.join(',')}]';
      } else if (t.dueTime != null) {
        line += ', due:${t.dueTime}';
      }
      if (t.weekdays.isNotEmpty) {
        line += ', weekdays:[${t.weekdays.join(',')}]';
      }
      line += '}';
      return line;
    }).join('\n');

    final markdown = '''---
id: $id
target_metrics:
  wisdom: $_wisdomReward
  strength: $_strengthReward
  endurance: $_enduranceReward
tags:
$tagsYaml
---

# ${_titleCtrl.text.trim()}

${_descCtrl.text.trim()}

$tasksMarkdown
''';

    ref.read(humanAgentProvider.notifier).addCustomSkill(markdown);
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      initialChildSize: 0.92,
      minChildSize: 0.5,
      maxChildSize: 0.98,
      builder: (ctx, scrollCtrl) {
        return Container(
          decoration: const BoxDecoration(
            color: AppColors.notebookBg,
            borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
          ),
          child: Column(
            children: [
              _buildSheetHeader(),
              Expanded(
                child: ListView(
                  controller: scrollCtrl,
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 40),
                  children: [
                    _sectionCard(
                        'PROTOCOL INFO',
                        Column(
                          children: [
                            TextField(
                              controller: _titleCtrl,
                              style: const TextStyle(fontFamily: 'monospace'),
                              decoration: const InputDecoration(
                                labelText: 'Protocol Name *',
                                labelStyle:
                                    TextStyle(fontFamily: 'monospace'),
                                border: OutlineInputBorder(),
                              ),
                            ),
                            const SizedBox(height: 12),
                            TextField(
                              controller: _descCtrl,
                              maxLines: 2,
                              style: const TextStyle(fontFamily: 'monospace'),
                              decoration: const InputDecoration(
                                labelText: 'Description',
                                labelStyle:
                                    TextStyle(fontFamily: 'monospace'),
                                border: OutlineInputBorder(),
                              ),
                            ),
                          ],
                        )),
                    _sectionCard(
                        'ATTRIBUTE REWARDS',
                        Column(
                          children: [
                            _AttributeStepper(
                              label: 'WISDOM',
                              value: _wisdomReward,
                              color: AppColors.wisdom,
                              onChanged: (v) =>
                                  setState(() => _wisdomReward = v),
                            ),
                            const SizedBox(height: 10),
                            _AttributeStepper(
                              label: 'STRENGTH',
                              value: _strengthReward,
                              color: AppColors.strength,
                              onChanged: (v) =>
                                  setState(() => _strengthReward = v),
                            ),
                            const SizedBox(height: 10),
                            _AttributeStepper(
                              label: 'ENDURANCE',
                              value: _enduranceReward,
                              color: AppColors.endurance,
                              onChanged: (v) =>
                                  setState(() => _enduranceReward = v),
                            ),
                          ],
                        )),
                    _sectionCard(
                        'CATEGORY TAGS',
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            // Existing tags as deletable chips
                            if (_tags.isNotEmpty)
                              Wrap(
                                spacing: 6,
                                runSpacing: 6,
                                children: _tags.map((tag) {
                                  return Chip(
                                    label: Text(tag,
                                        style: const TextStyle(
                                            fontFamily: 'monospace',
                                            fontSize: 12)),
                                    backgroundColor:
                                        AppColors.wisdom.withValues(alpha: 0.1),
                                    side: BorderSide(
                                        color: AppColors.wisdom
                                            .withValues(alpha: 0.3)),
                                    deleteIconColor: AppColors.wisdom,
                                    onDeleted: () =>
                                        setState(() => _tags.remove(tag)),
                                    materialTapTargetSize:
                                        MaterialTapTargetSize.shrinkWrap,
                                    labelStyle: const TextStyle(
                                        color: AppColors.wisdom),
                                  );
                                }).toList(),
                              ),
                            const SizedBox(height: 10),
                            // Add new tag input
                            Row(
                              children: [
                                Expanded(
                                  child: TextField(
                                    controller: _tagInputCtrl,
                                    style: const TextStyle(
                                        fontFamily: 'monospace', fontSize: 13),
                                    decoration: const InputDecoration(
                                      hintText: 'Add new tag…',
                                      hintStyle:
                                          TextStyle(fontFamily: 'monospace'),
                                      border: OutlineInputBorder(),
                                      isDense: true,
                                      contentPadding: EdgeInsets.symmetric(
                                          horizontal: 10, vertical: 10),
                                    ),
                                    onSubmitted: (v) {
                                      final t = v.trim();
                                      if (t.isNotEmpty &&
                                          !_tags.contains(t)) {
                                        setState(() {
                                          _tags.add(t);
                                          _tagInputCtrl.clear();
                                        });
                                      }
                                    },
                                  ),
                                ),
                                const SizedBox(width: 8),
                                ElevatedButton(
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: AppColors.wisdom,
                                    foregroundColor: Colors.white,
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 14, vertical: 12),
                                    shape: RoundedRectangleBorder(
                                        borderRadius:
                                            BorderRadius.circular(8)),
                                  ),
                                  onPressed: () {
                                    final t = _tagInputCtrl.text.trim();
                                    if (t.isNotEmpty && !_tags.contains(t)) {
                                      setState(() {
                                        _tags.add(t);
                                        _tagInputCtrl.clear();
                                      });
                                    }
                                  },
                                  child: const Text('ADD',
                                      style: TextStyle(
                                          fontFamily: 'monospace',
                                          fontWeight: FontWeight.bold,
                                          fontSize: 12)),
                                ),
                              ],
                            ),
                          ],
                        )),
                    _buildTasksSection(),
                    const SizedBox(height: 24),
                    SizedBox(
                      width: double.infinity,
                      height: 50,
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.textPrimary,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10)),
                        ),
                        onPressed: _save,
                        child: const Text(
                          'SAVE PROTOCOL',
                          style: TextStyle(
                            fontFamily: 'monospace',
                            fontWeight: FontWeight.bold,
                            letterSpacing: 1.0,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildSheetHeader() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      decoration: const BoxDecoration(
        color: AppColors.surface,
        border: Border(bottom: BorderSide(color: AppColors.border)),
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: Row(
        children: [
          const Expanded(
            child: Text(
              'NEW PROTOCOL',
              style: TextStyle(
                fontFamily: 'monospace',
                fontWeight: FontWeight.bold,
                fontSize: 15,
                letterSpacing: 1.2,
                color: AppColors.textPrimary,
              ),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.close, color: AppColors.textSecondary),
            onPressed: () => Navigator.pop(context),
          ),
        ],
      ),
    );
  }

  Widget _sectionCard(String title, Widget content) {
    return Container(
      margin: const EdgeInsets.only(top: 16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
            child: Text(
              title,
              style: const TextStyle(
                fontFamily: 'monospace',
                fontSize: 10,
                fontWeight: FontWeight.bold,
                letterSpacing: 1.2,
                color: AppColors.textSecondary,
              ),
            ),
          ),
          const Divider(height: 1, color: AppColors.border),
          Padding(
            padding: const EdgeInsets.all(16),
            child: content,
          ),
        ],
      ),
    );
  }

  Widget _buildTasksSection() {
    return Container(
      margin: const EdgeInsets.only(top: 16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 8, 4),
            child: Row(
              children: [
                const Expanded(
                  child: Text(
                    'TASKS',
                    style: TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 1.2,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ),
                TextButton.icon(
                  onPressed: () =>
                      setState(() => _tasks.add(_TaskFormData())),
                  icon: const Icon(Icons.add, size: 16),
                  label: const Text('ADD',
                      style: TextStyle(
                          fontFamily: 'monospace', fontSize: 12)),
                  style: TextButton.styleFrom(
                      foregroundColor: AppColors.wisdom),
                ),
              ],
            ),
          ),
          const Divider(height: 1, color: AppColors.border),
          if (_tasks.isEmpty)
            const Padding(
              padding: EdgeInsets.all(20),
              child: Center(
                child: Text(
                  'Tap ADD to create your first task',
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 13,
                    color: AppColors.textMuted,
                  ),
                ),
              ),
            )
          else
            ...List.generate(_tasks.length, (i) => _buildTaskForm(i)),
        ],
      ),
    );
  }

  Widget _buildTaskForm(int i) {
    final task = _tasks[i];
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        border: Border(
            bottom: BorderSide(
                color: i < _tasks.length - 1
                    ? AppColors.border
                    : Colors.transparent)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: TextField(
                  onChanged: (v) => task.title = v,
                  style: const TextStyle(fontFamily: 'monospace', fontSize: 13),
                  decoration: InputDecoration(
                    hintText: 'Task ${i + 1} title',
                    hintStyle: const TextStyle(fontFamily: 'monospace'),
                    border: const OutlineInputBorder(),
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(
                        horizontal: 10, vertical: 10),
                  ),
                ),
              ),
              IconButton(
                icon: const Icon(Icons.remove_circle_outline,
                    color: AppColors.strength, size: 20),
                onPressed: () => setState(() => _tasks.removeAt(i)),
              ),
            ],
          ),
          const SizedBox(height: 10),
          // Schedule chips
          const Text('SCHEDULE',
              style: TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 9,
                  fontWeight: FontWeight.bold,
                  color: AppColors.textMuted,
                  letterSpacing: 0.8)),
          const SizedBox(height: 6),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: _scheduleOptions.map((opt) {
                final (value, label) = opt;
                final sel = task.scheduleType == value;
                return GestureDetector(
                  onTap: () => setState(() => task.scheduleType = value),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 150),
                    margin: const EdgeInsets.only(right: 6),
                    padding: const EdgeInsets.symmetric(
                        horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: sel
                          ? AppColors.textPrimary
                          : AppColors.surfaceSubtle,
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(
                        color: sel
                            ? AppColors.textPrimary
                            : AppColors.border,
                      ),
                    ),
                    child: Text(
                      label,
                      style: TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                        color: sel ? Colors.white : AppColors.textSecondary,
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
          const SizedBox(height: 10),
          // XP points
          const Text('XP POINTS',
              style: TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 9,
                  fontWeight: FontWeight.bold,
                  color: AppColors.textMuted,
                  letterSpacing: 0.8)),
          const SizedBox(height: 6),
          Row(
            children: _pointOptions.map((pt) {
              final sel = task.points == pt;
              return GestureDetector(
                onTap: () => setState(() => task.points = pt),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 150),
                  margin: const EdgeInsets.only(right: 6),
                  width: 36,
                  height: 32,
                  decoration: BoxDecoration(
                    color: sel ? AppColors.wisdom : AppColors.surfaceSubtle,
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(
                        color: sel ? AppColors.wisdom : AppColors.border),
                  ),
                  child: Center(
                    child: Text(
                      '$pt',
                      style: TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: sel ? Colors.white : AppColors.textSecondary,
                      ),
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
          // Repeat count (non-once schedule)
          if (task.scheduleType != 'once') ...[
            const SizedBox(height: 10),
            Text(
              task.scheduleType == 'weekly'
                  ? 'SESSIONS PER WEEK'
                  : task.scheduleType == 'daily'
                      ? 'REPS PER DAY'
                      : 'REPETITIONS',
              style: const TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 9,
                  fontWeight: FontWeight.bold,
                  color: AppColors.textMuted,
                  letterSpacing: 0.8),
            ),
            const SizedBox(height: 6),
            Row(
              children: [1, 2, 3, 4, 5, 7].map((n) {
                final sel = task.repeatCount == n;
                return GestureDetector(
                  onTap: () => setState(() {
                    task.repeatCount = n;
                    task.instanceDueTimes.clear();
                  }),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 150),
                    margin: const EdgeInsets.only(right: 6),
                    width: 34,
                    height: 30,
                    decoration: BoxDecoration(
                      color: sel ? AppColors.endurance : AppColors.surfaceSubtle,
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(
                          color: sel ? AppColors.endurance : AppColors.border),
                    ),
                    child: Center(
                      child: Text(
                        '$n',
                        style: TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: sel ? Colors.white : AppColors.textSecondary,
                        ),
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
          ],
          // Weekday picker for weekly tasks
          if (task.scheduleType == 'weekly') ...[
            const SizedBox(height: 10),
            const Text('WEEKDAYS  (optional)',
                style: TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 9,
                    fontWeight: FontWeight.bold,
                    color: AppColors.textMuted,
                    letterSpacing: 0.8)),
            const SizedBox(height: 6),
            Row(
              children: List.generate(7, (idx) {
                final day = idx + 1; // 1=Mon..7=Sun
                final sel = task.weekdays.contains(day);
                return GestureDetector(
                  onTap: () => setState(() => sel
                      ? task.weekdays.remove(day)
                      : task.weekdays.add(day)),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 150),
                    margin: const EdgeInsets.only(right: 5),
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      color: sel
                          ? HAPTab.weekly.color
                          : AppColors.surfaceSubtle,
                      shape: BoxShape.circle,
                      border: Border.all(
                          color: sel
                              ? HAPTab.weekly.color
                              : AppColors.border),
                    ),
                    child: Center(
                      child: Text(
                        _weekdayLabels[idx],
                        style: TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: sel ? Colors.white : AppColors.textSecondary,
                        ),
                      ),
                    ),
                  ),
                );
              }),
            ),
          ],
          // Due time: single (daily + 1 rep) or per-rep (daily + N reps)
          if (task.scheduleType == 'daily') ...[
            const SizedBox(height: 12),
            if (task.repeatCount == 1) ...[
              const Text('DUE TIME',
                  style: TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 9,
                      fontWeight: FontWeight.bold,
                      color: AppColors.textMuted,
                      letterSpacing: 0.8)),
              const SizedBox(height: 6),
              _DueTimeRow(
                currentTime: task.dueTime,
                onChanged: (t) => setState(() => task.dueTime = t),
              ),
            ] else ...[
              Text(
                'DUE TIME PER REP  (${task.repeatCount} reps)',
                style: const TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 9,
                    fontWeight: FontWeight.bold,
                    color: AppColors.textMuted,
                    letterSpacing: 0.8),
              ),
              const SizedBox(height: 8),
              ...List.generate(task.repeatCount, (idx) {
                final rep = idx + 1;
                final current = task.instanceDueTimes[rep];
                return Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(
                    children: [
                      Container(
                        width: 28,
                        height: 28,
                        decoration: BoxDecoration(
                          color: AppColors.endurance.withValues(alpha: 0.1),
                          shape: BoxShape.circle,
                        ),
                        child: Center(
                          child: Text('$rep',
                              style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                  color: AppColors.endurance,
                                  fontFamily: 'monospace')),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _DueTimeRow(
                          currentTime: current,
                          onChanged: (t) => setState(
                              () => task.instanceDueTimes[rep] = t!),
                        ),
                      ),
                    ],
                  ),
                );
              }),
            ],
          ],
        ],
      ),
    );
  }
}

class _AttributeStepper extends StatelessWidget {
  final String label;
  final int value;
  final Color color;
  final void Function(int) onChanged;

  const _AttributeStepper({
    required this.label,
    required this.value,
    required this.color,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        SizedBox(
          width: 80,
          child: Text(
            label,
            style: TextStyle(
              fontFamily: 'monospace',
              fontSize: 11,
              fontWeight: FontWeight.bold,
              color: color,
              letterSpacing: 0.5,
            ),
          ),
        ),
        IconButton(
          icon: const Icon(Icons.remove, size: 18),
          onPressed:
              value > 0 ? () => onChanged((value - 1).clamp(0, 999)) : null,
          color: color,
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
        ),
        Container(
          width: 50,
          height: 34,
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Center(
            child: Text(
              '$value',
              style: TextStyle(
                fontFamily: 'monospace',
                fontWeight: FontWeight.bold,
                color: color,
                fontSize: 15,
              ),
            ),
          ),
        ),
        IconButton(
          icon: const Icon(Icons.add, size: 18),
          onPressed:
              value < 999 ? () => onChanged((value + 1).clamp(0, 999)) : null,
          color: color,
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
        ),
      ],
    );
  }
}

// ── Due-time row: preset chips + custom picker ────────────────────────────────

class _DueTimeRow extends StatelessWidget {
  final String? currentTime;
  final void Function(String?) onChanged;

  const _DueTimeRow({required this.currentTime, required this.onChanged});

  static const _presets = ['07:00', '08:00', '09:00', '12:00', '18:00', '21:00'];

  Future<void> _pickCustom(BuildContext context) async {
    final parts = currentTime?.split(':');
    final initial = TimeOfDay(
      hour: int.tryParse(parts?[0] ?? '') ?? 9,
      minute: int.tryParse(parts?.length == 2 ? parts![1] : '0') ?? 0,
    );
    final picked = await showTimePicker(context: context, initialTime: initial);
    if (picked != null) {
      onChanged(
          '${picked.hour.toString().padLeft(2, '0')}:${picked.minute.toString().padLeft(2, '0')}');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        ..._presets.map((t) {
          final selected = currentTime == t;
          return GestureDetector(
            onTap: () => onChanged(selected ? null : t),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: selected
                    ? AppColors.endurance.withValues(alpha: 0.15)
                    : AppColors.surfaceSubtle,
                borderRadius: BorderRadius.circular(6),
                border: Border.all(
                  color: selected ? AppColors.endurance : AppColors.border,
                ),
              ),
              child: Text(
                t,
                style: TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 11,
                  fontWeight: selected ? FontWeight.bold : FontWeight.normal,
                  color: selected ? AppColors.endurance : AppColors.textSecondary,
                ),
              ),
            ),
          );
        }),
        GestureDetector(
          onTap: () => _pickCustom(context),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: (currentTime != null && !_presets.contains(currentTime))
                  ? AppColors.endurance.withValues(alpha: 0.15)
                  : AppColors.surfaceSubtle,
              borderRadius: BorderRadius.circular(6),
              border: Border.all(
                color: (currentTime != null && !_presets.contains(currentTime))
                    ? AppColors.endurance
                    : AppColors.border,
              ),
            ),
            child: Text(
              (currentTime != null && !_presets.contains(currentTime))
                  ? currentTime!
                  : 'Custom…',
              style: TextStyle(
                fontFamily: 'monospace',
                fontSize: 11,
                color: (currentTime != null && !_presets.contains(currentTime))
                    ? AppColors.endurance
                    : AppColors.textMuted,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
