# TODO — Human Agent Protocol

## Bug Fixes (High Priority)

- [x] **Fix async init race** — Converted `HumanAgentNotifier` to `AsyncNotifier<HumanMetrics>`; `build()` is now async and the UI shows a loader until prefs are ready.
- [x] **Fix point attribution** — Task points now distributed proportionally across `targetMetrics` ratios (e.g., wisdom:15 + endurance:5 → 75%/25% split per task).
- [x] **Fix `ref.watch(notifier)`** — `checkIsTaskValidlyComplete`, `isTaskCompletedToday`, `isTaskCompletedThisWeek` moved to pure methods on `HumanMetrics`; UI calls `metrics.checkIsTaskValidlyComplete(...)` directly.
- [x] **Fix metric progress bar scale** — Display cap raised from 500 to 1000.
- [x] **Fix `technical_endurance` in openclaw.md** — Renamed to `endurance`; skill now awards endurance XP correctly.
- [x] **Fix `TextEditingController` leak** — Custom skill dialog extracted to `_CreateCustomSkillDialog` StatefulWidget with proper `dispose()`.

## Core Feature Gaps

- [ ] **Skill completion bonus** — When all tasks in a skill are marked complete, award the `target_metrics` totals (wisdom/strength/endurance from YAML frontmatter) as a one-time bonus. Track with a `completed_skill_{id}` key in prefs.
- [ ] **Weekly repeat count** — Support `{points:X, repeat:3}` syntax for tasks that must be done N times per week. Parser and state need to track `task_{id}_count` per week.
- [ ] **Dynamic marketplace discovery** — Scan `assets/skills/` at runtime using an asset manifest instead of hardcoding filenames in `_loadSkills()`. New `.md` files should appear automatically.
- [ ] **Custom skill deletion** — Add a long-press or swipe-to-delete gesture for custom skills. Store skills with UUIDs so they can be individually removed.
- [ ] **Examination / Walkthrough View** — When DEPLOYing a skill, add a step-by-step mode that presents one task at a time with the skill's Markdown rendered above it (use `flutter_markdown`). This is the core "examination" flow from the spec.

## Daily Daemon Improvements

- [ ] **Remove hardcoded task IDs** — `evaluateDailyDaemon()` hardcodes `morning_routine_v1_task_0/1/2`. Parse the morning routine skill dynamically and check all its tasks.
- [ ] **Correct penalty threshold** — Spec says penalty triggers if morning routine isn't done by **7:30 AM**, not 9 AM. Fix the hour check.
- [ ] **Periodic re-evaluation** — Currently only runs at startup and on task toggle. Add a `Timer.periodic` to re-check every minute so the UI updates automatically when the threshold hour is crossed.

## UI / UX

- [ ] **Split `mission_control.dart`** — 609 lines is too large. Extract: `_SkillModuleCard`, `_MetricsDashboard`, `_TaskVerificationModal`, `_CreateSkillModal` into separate widget files under `lib/ui/widgets/`.
- [ ] **Tag filtering in Marketplace** — Add filter chips (Daily, Physical, AI, DevOps, etc.) above the marketplace grid.
- [ ] **Metrics display** — Show numeric value + a level label (e.g., "LVL 3") beside each bar. Define level thresholds.
- [ ] **Skill detail screen** — Tapping a skill card should show a full description screen with the raw Markdown rendered, before opening the verification modal.
- [ ] **Empty state illustrations** — Replace plain text empty states with iconography.
- [ ] **Degradation alert** — Show a dismissible banner or local notification when the penalty activates.

## Data & Persistence

- [ ] **Migrate to structured storage** — Replace raw `SharedPreferences` string keys with a local SQLite DB (`sqflite`) or `Hive` for scalability as skill/task counts grow.
- [ ] **Export / import** — Allow exporting all metrics + completions as JSON for backup and migration.

## Testing

- [ ] **Unit tests for `HumanAgentNotifier`** — Test `toggleTaskCompletion`, `evaluateDailyDaemon`, penalty logic, and daily/weekly/one-off completion modes.
- [ ] **Unit tests for `MarkdownParserService`** — Test YAML frontmatter parsing, task regex, edge cases (missing fields, unknown metric keys).
- [ ] **Widget tests for `_TaskVerificationModal`** — Verify task toggle updates state and displays correct XP values.

## Future / Stretch Goals

- [ ] **Verification Gates** — Certain tasks require proof before awarding points: file existence check (check if a local path exists), or photo upload prompt.
- [ ] **Streak tracking** — Track daily consecutive completions of System Press and show a streak counter.
- [ ] **Notifications** — Local push notification at 7:30 AM if morning routine tasks are incomplete.
- [ ] **Skill import from URL / clipboard** — Paste a raw Markdown URL or text to install a new skill.
- [ ] **History log** — Show a timeline of completed tasks and awarded points per day.
