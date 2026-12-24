# Human Skills: CLAUDE.md

Flutter app for learning human skills (swimming, guitar, habits…) from shareable
Markdown skill files: a learning path of lessons, then spaced-repetition practice.
Phone-first; desktop/web render a 520 px column. See README.md for the overview and
`skills/README.md` for the skill file format (the source of truth for the format).

## Layout

- `lib/models/skill.dart`: Skill → SkillUnit → Lesson → `SkillStep` (sealed: LearnStep,
  QuizStep, DrillStep). Pure Dart, **no Flutter imports** (tool/ uses it).
- `lib/services/skill_parser.dart`: parser. Throws `SkillFormatException(message, line)`.
  Headings: `#` title, `##` unit, `###` lesson (`{id: …}` pins the id), `####` step
  (`Learn|Read|Tip|学习`, `Quiz|Question|测验`, `Drill|Practice|Exercise|练习`, optional
  `: title`, drill attrs `{reps, sets, time, log}`). Headings inside ``` fences are ignored.
  Video lines `▶ [caption](url) {to: m:ss}` become `SkillStep.videos` (start from `t=`).
  A `Check: …` line under a unit → `SkillUnit.check`.
  Frontmatter `metrics:` → `Skill.metrics`. A `## Routines` section (not a unit) holds
  `### Title {every: day|week, times, after: lesson-id, log: ids}` → `Skill.routines`.
- `lib/services/skill_index.dart` + `tool/build_index.dart`: validate `skills/*.md`, write
  `skills/index.json`. File name must equal `<id>.md`. Pure Dart.
- `lib/services/catalog.dart`: bundled skills (AssetManifest `skills/*.md`) merged with the
  GitHub registry (`raw.githubusercontent.com/leondgarse/human_agent/main/skills/index.json`);
  newer `version` wins. `shareToRegistryUri` → GitHub "new file" page for PRs.
- `lib/state/progress.dart`: `AppData` (installed markdown, completed lessons, reviews,
  xpByDay, daily goal, `logs`) + pure logic: streaks, Leitner review (`reviewIntervals`
  1/2/4/8/16/32 days; hard→box 0, ok +1, easy +2), `practiceDeck`, `dueItems`, `planSession`,
  `routineStatuses` (a routine is "done" via `LogEntry`s with its `routineId` in the
  current day / Monday-based week), `best`/`latest` metric values.
- `lib/state/app_state.dart`: `appProvider` (AsyncNotifier, persisted as JSON under
  prefs key `hap.v2`), `installedSkillsProvider`, `currentSkillProvider`,
  `dueCountProvider`, `clockProvider` (override in tests to control "today").
- `lib/state/backup.dart`: export/import file format (`encodeBackup`/`decodeBackup`, strict
  validation, throws `BackupException`). `lib/services/backup_files.dart` opens the system
  file dialogs (`backupFilesProvider`, override in tests). New persisted `AppData` fields
  are included automatically; add checks for them in `_isValid`.
- `lib/services/ai_course.dart`: prompts to adapt/create a course in any AI chat app and
  `readAiCourse` for the pasted answer (no network calls). AI courses get an id ending in
  `_mine`, so registry updates never overwrite them. When the skill format changes, update
  its `_formatRules`. UI: `lib/ui/ai_course_screen.dart`; saving: `installAiCourse`.
- Practice history: every drill done adds a `DrillRecord` (`AppData.drills`, keyed by skill
  and drill *title*, so renaming a drill starts a new history). Reps and seconds come from
  `DrillTracker`. UI: `lib/ui/drill_history.dart`.
- Reminders: `lib/state/reminders.dart` plans 14 days of notifications (pure),
  `lib/services/notifications.dart` wraps the plugin (`notificationsProvider`, override in
  tests), `lib/ui/reminder_sync.dart` reschedules on every change and on resume.
  flutter_local_notifications stays at 22.x until the project moves to AGP 9 / SDK 37.
- `lib/ui/`: `shell.dart` (tabs Learn/Today/Log/Explore/Profile, `tabProvider`),
  `learn_tab.dart` (path, plan banner, onboarding, skill switcher), `today_tab.dart`
  (routines + review), `log_tab.dart` (metric trends `TrendChart`, history),
  `routines.dart` (RoutineCard/sheet, RoutineScreen, LogEntryScreen), `session_screens.dart`
  (LessonScreen, PracticeScreen, CompleteScreen), `step_runner.dart` (step views with
  `StepMode` lesson/practice/routine, DrillTracker), `media.dart` (VideoCard, metric
  input parsing; `thumbnailImage` is swappable for screenshot tests), `explore_tab.dart`
  (+ ImportSheet), `profile_tab.dart`, `skill_editor.dart`, `widgets.dart`, `theme.dart`.

## Conventions

- Progress keys: lesson ids are slugs of titles; practice keys are
  `skillId/lessonId/stepIndex`. Renaming lessons or reordering steps orphans progress,
  so tell skill authors to use `{id: …}`.
- Lessons unlock in order (`AppData.nextLesson`), counting *passed* lessons: done, or marked
  known (`knownLessons`, set in `ui/level_sheet.dart` or a lesson's sheet). Known lessons earn
  no XP and stay out of the practice deck, so use `isLessonDone` there and `isLessonPassed`
  for unlocking and progress.
- XP: lesson 10 (+5 perfect, replay 5), practice item 2, routine 10, free log entry 5,
  values logged inside a lesson 0.
- Videos open externally (`url_launcher`); there is no in-app player.
- Respect reduce-motion (`MediaQuery.disableAnimationsOf`) for looping animations;
  widget tests rely on it to let `pumpAndSettle` finish.
- Monospace text needs `fontFamilyFallback: monoFallback` (Apple has no 'monospace').
- After editing anything in `skills/`, run `dart run tool/build_index.dart`.

## Commands

```bash
flutter test                                  # all tests (screenshots skipped)
flutter analyze
dart run tool/build_index.dart [--check]
SCREENSHOTS=1 flutter test test/screenshots   # writes docs/screenshots/*.png
flutter run -d macos
```

## Release (Google Play)

- App id `io.github.leondgarse.humanskills` (permanent on Play). Debug builds and the CI
  APK (`SIDELOAD=1`, debug-signed) use a `.dev` suffix so they install next to it.
- Release builds need `android/key.properties` + `keys/upload-keystore.jks` (git-ignored)
  and fail without them.
- `.github/workflows/publish.yml`: pushing a `vX.Y.Z` tag uploads to the internal track;
  versionCode = X*10000 + Y*100 + Z, never reuse a version. Build only:
  `gh workflow run publish.yml -f publish=false`.
