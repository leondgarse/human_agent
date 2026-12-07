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
  `: title`, drill attrs `{reps, sets, time}`). Headings inside ``` fences are ignored.
- `lib/services/skill_index.dart` + `tool/build_index.dart`: validate `skills/*.md`, write
  `skills/index.json`. File name must equal `<id>.md`. Pure Dart.
- `lib/services/catalog.dart`: bundled skills (AssetManifest `skills/*.md`) merged with the
  GitHub registry (`raw.githubusercontent.com/leondgarse/human_agent/main/skills/index.json`);
  newer `version` wins. `shareToRegistryUri` → GitHub "new file" page for PRs.
- `lib/state/progress.dart`: `AppData` (installed markdown, completed lessons, reviews,
  xpByDay, daily goal) + pure logic: streaks, Leitner review (`reviewIntervals`
  1/2/4/8/16/32 days; hard→box 0, ok +1, easy +2), `practiceDeck`, `dueItems`, `planSession`.
- `lib/state/app_state.dart`: `appProvider` (AsyncNotifier, persisted as JSON under
  prefs key `hap.v2`), `installedSkillsProvider`, `currentSkillProvider`,
  `dueCountProvider`, `clockProvider` (override in tests to control "today").
- `lib/ui/`: `shell.dart` (tabs, `tabProvider`), `learn_tab.dart` (path, onboarding,
  skill switcher), `session_screens.dart` (LessonScreen, PracticeScreen, CompleteScreen),
  `step_runner.dart` (step views, DrillTracker), `explore_tab.dart` (+ ImportSheet),
  `profile_tab.dart`, `skill_editor.dart`, `widgets.dart` (ChunkyButton, Panel, …),
  `theme.dart` (`C` colours).

## Conventions

- Progress keys: lesson ids are slugs of titles; practice keys are
  `skillId/lessonId/stepIndex`. Renaming lessons or reordering steps orphans progress,
  so tell skill authors to use `{id: …}`.
- Lessons unlock strictly in order (`AppData.nextLesson`).
- XP: lesson 10 (+5 perfect, replay 5), practice item 2.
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
