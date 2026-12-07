# Human Agent Protocol — CLAUDE.md

## Project Overview

**Human Agent Protocol (HAP)** is a Flutter gamification app that treats the user as an AI-style "agent" completing real-world skills. Skills are defined in Markdown files with YAML frontmatter and tracked via three metrics: Wisdom, Strength, and Endurance.

## Architecture

```
lib/
├── main.dart                              # ProviderScope root, MaterialApp, light theme
├── models/skill_profile.dart              # SkillProfile, SkillTask (scheduleType: once/daily/weekly)
├── services/markdown_parser_service.dart  # YAML frontmatter + task regex parser
├── state/human_agent_state.dart           # AsyncNotifier<HumanMetrics> + SharedPreferences
└── ui/mission_control.dart                # All UI — AppBar, tabs, cards, modals, create sheet

assets/skills/
├── morning_routine.md      # id: morning_routine_v1       (Daily, Endurance)
├── gym_workout.md          # id: gym_workout_v1           (Weekly, Strength ×3/session)
├── deploy_openclaw.md      # id: openclaw_v1              (One-off, Wisdom+Endurance)
└── work_life_balance.md    # id: work_life_balance_v1     (Daily+Weekly, Wisdom+Endurance)
```

## Design System (`AppColors` in `mission_control.dart`)

| Token | Value | Use |
|---|---|---|
| `bg` | `#F7F8FA` | Page background |
| `surface` | `#FFFFFF` | Cards, sheets, dialogs |
| `surfaceSubtle` | `#F3F4F6` | Input backgrounds, row headers |
| `border` | `#E5E7EB` | Dividers, card borders |
| `textPrimary` | `#111827` | Headings, labels |
| `textSecondary` | `#6B7280` | Descriptions, secondary text |
| `textMuted` | `#9CA3AF` | Hints, disabled text |
| `wisdom` | `#2563EB` | Blue — cognitive skills |
| `strength` | `#DC2626` | Red — physical skills |
| `endurance` | `#D97706` | Amber — consistency skills |
| `success` | `#16A34A` | DAILY badge, completed state |

Typography: `fontFamily: 'monospace'` throughout for the agent/terminal aesthetic.

## Skill Markdown Format

```yaml
---
id: my_skill_v1
target_metrics:
  wisdom: 15
  strength: 0
  endurance: 5
tags:
  - AI
  - DevOps
---

# Skill Title

Description text.

- [ ] Task name {points:5}
- [ ] Daily task {points:10, type:daily}
- [ ] Daily with due time {points:10, type:daily, due:08:30}
- [ ] Weekly task {points:5, type:weekly}
- [ ] Weekly multi-session {points:10, type:weekly, repeat:3}
```

`target_metrics` keys: `wisdom`, `strength`, `endurance` only (others silently ignored).
Task `type:` values: `once` (default) | `daily` | `weekly`.
`repeat:N` — creates N individually-checkable instances per period (stored as `{id}_inst_1` … `{id}_inst_N`).
`due:HH:MM` — shows a time badge on the task row; enables "Add to Google Calendar" button.
Backwards-compat: skill-level `tags: [Daily]` or `tags: [Weekly]` still infer type for old `.md` files without explicit `type:`.

## State Management

- **Provider**: `humanAgentProvider` → `AsyncNotifierProvider<HumanAgentNotifier, HumanMetrics>`
- **Init**: `build()` is `async` — waits for `SharedPreferences` before emitting state (no flash)
- **Persistence**: `SharedPreferences` — task completion timestamps as `task_date_{id}` keys
- **Penalty**: `_applyDailyPenalty()` checks morning routine tasks by ID; applies 0.8× if time ≥ 07:30 and incomplete

## Task Completion Logic

Pure methods on `HumanMetrics` — no notifier calls in UI:
- `isTaskCompletedToday(id)` — same calendar day
- `isTaskCompletedThisWeek(id)` — within current Mon–Sun week
- `checkIsTaskValidlyComplete(id, isDaily, isWeekly)` — dispatch to above
- `completedInstanceCount(baseId, repeatCount, isDaily, isWeekly)` — returns how many of N instances are complete for the period

Multi-instance storage: single instances use key `{id}`; repeat tasks use `{id}_inst_1` … `{id}_inst_N`. Both are automatically picked up by the `task_date_` prefix scan in `build()`.

## Key UI Widgets

| Widget | File:line | Purpose |
|---|---|---|
| `MissionControl` | mission_control.dart | Root screen, TabController |
| `_SystemStatusBanner` | | Degraded/optimal ribbon |
| `_MetricsDashboard` | | Three metric tiles (Wisdom/Strength/Endurance) |
| `_ActiveProtocolsTab` | | ListView of installed skills |
| `_MarketplaceTab` | | ListView of all available skills |
| `_SkillCard` | | Card with color accent, progress bar, reward badges, action button |
| `_DeployModal` | | DraggableScrollableSheet task checklist |
| `_TaskRow` | | Single task row: animated checkbox, type badge, time badge, XP badge, calendar button |
| `_TimeBadge` | | Orange clock badge showing `due:HH:MM` time |
| `_CreateSkillSheet` | | Full-screen bottom sheet form for creating custom protocols |
| `_AttributeStepper` | | +/− stepper for wisdom/strength/endurance reward fields |

## Create Skill Sheet

`_CreateSkillSheet` is a `ConsumerStatefulWidget` shown via `showModalBottomSheet(isScrollControlled: true)`.

Sections:
1. **Protocol Info** — name (required) + description
2. **Attribute Rewards** — `_AttributeStepper` per metric (0–999)
3. **Category Tags** — toggle chips: Daily, AI, Physical, DevOps, Custom, Cognitive, Health
4. **Tasks** — dynamic list, each task has:
   - Title `TextField`
   - Schedule chips: ONE-OFF / DAILY / WEEKLY
   - XP points selector: `[1] [3] [5] [10] [15] [20]`
   - Repeat count selector `[1] [2] [3] [4] [5] [7]` (shown when schedule ≠ once; label = "SESSIONS PER WEEK" / "REPS PER DAY")
   - Due time presets + "Custom…" `showTimePicker` (shown when schedule == daily)

## Point Distribution

When a task is toggled in `_DeployModal`, XP is distributed proportionally:
```
total = skill.totalWisdom + skill.totalStrength + skill.totalEndurance
wGain = (task.points * skill.totalWisdom / total).round()
```
If `total == 0` (no target_metrics set), all XP goes to wisdom.

## Known Issues (Remaining)

1. **Morning routine tasks hardcoded** — `evaluateDailyDaemon()` checks `morning_routine_v1_task_0/1/2` by ID.
2. **Marketplace hardcoded** — new `.md` files require code changes in `_loadSkills()`.
3. **No skill completion bonus** — `target_metrics` totals never awarded as a one-time completion reward.
4. **Android url_launcher** — requires `<queries>` block in `AndroidManifest.xml` for https scheme on API 30+.

## Fixed Bugs (History)

- Async init race → `AsyncNotifier`, `build()` is async
- Point attribution → proportional distribution
- `ref.watch(notifier)` anti-pattern → pure `HumanMetrics` methods
- Metric bar scale → display cap 500 → 1000
- `technical_endurance` key → renamed to `endurance`
- `TextEditingController` leak → proper `dispose()` in StatefulWidget
- Penalty threshold → corrected from 9 AM to 7:30 AM
- Per-task schedule types → `SkillTask.scheduleType` field, markdown `{type:daily/weekly}`
- UI redesign → proper task management form, no raw text editor
- Multi-instance repeating tasks → `repeat:N` creates N checkable instances per period
- Per-task due time → `due:HH:MM` shows `_TimeBadge`; "Add to Google Calendar" via `url_launcher`
- Work Life Balance skill → `work_life_balance_v1` with 8 daily/weekly tasks

## Commands

```bash
flutter run -d linux       # Linux desktop
flutter run -d android     # Android
flutter run -d chrome      # Web
flutter test               # Tests
flutter build apk          # Release APK
```

## Dependencies

| Package | Version | Purpose |
|---|---|---|
| flutter_riverpod | ^3.3.1 | State management (AsyncNotifier) |
| flutter_markdown | ^0.7.7+1 | Available, not yet used in UI |
| yaml | ^3.1.3 | YAML frontmatter parsing |
| shared_preferences | ^2.5.4 | Local persistence |
| url_launcher | ^6.3.1 | Google Calendar deep-link from task rows |
