# Human Skills

Learn real-world skills, like freestyle swimming or guitar, in short lessons, then
practise them for real until they stick.

Like an AI agent's `SKILL.md`, every skill is **one Markdown file**. Anyone can
write one and share it with everyone else through this repository.

<p>
  <img src="docs/screenshots/learn.png" width="200" alt="Learning path">
  <img src="docs/screenshots/lesson_quiz.png" width="200" alt="Quiz with feedback">
  <img src="docs/screenshots/lesson_drill.png" width="200" alt="Drill with rep counter">
  <img src="docs/screenshots/practice.png" width="200" alt="Practice tab">
</p>

## How it works

- **Learn**: each skill is a path of units and lessons that unlock in order. A lesson
  is a few steps: **Learn** cards, **Quiz** questions (missed ones come back at the end of
  the lesson) and **Drills** you physically do, with a rep counter or timer. Not at the
  pool right now? Tap *Later* and the drill waits in Practice.
- **Practice**: every quiz and drill from a finished lesson joins your practice deck.
  Rate each one *Hard / OK / Easy* and it comes back after 1 to 32 days (spaced
  repetition), so you practise what you are about to forget.
- **Progress**: XP, a daily goal, a day streak and an activity heatmap.
- **Share**: browse community skills in **Explore**, import any skill from a link,
  write your own in the in-app editor, and publish it with one tap. The app opens
  GitHub with your file ready for a pull request.

## Write a skill

```markdown
---
id: freestyle_swimming
name: Freestyle Swimming
description: Go from floating to swimming 100 m of relaxed front crawl.
icon: 🏊
color: "#0EA5E9"
level: beginner
tags: [sports, water]
---

# Freestyle Swimming

## Water comfort                      ← unit

### Breathe out underwater            ← lesson

#### Learn
Breathe **out** continuously while your face is in the water…

#### Quiz
Your face is in the water. What should you be doing?
- [ ] Holding your breath
- [x] Breathing out slowly
> Exhaling underwater means you only need to inhale when you turn.

#### Drill: Bobbing {reps: 10}
Stand in chest-deep water, sink, hum out bubbles, push up and inhale.
```

The full format is in [`skills/README.md`](skills/README.md). Existing skills:
[swimming](skills/freestyle_swimming.md), [guitar](skills/guitar_basics.md),
[gym](skills/gym_fundamentals.md), [morning routine](skills/morning_routine.md),
[work-life balance](skills/work_life_balance.md), [OpenClaw](skills/deploy_openclaw.md).

### Share it

1. Add `skills/<id>.md` (the in-app **Share** button opens GitHub's editor pre-filled).
2. Run `dart run tool/build_index.dart` to validate it and update `skills/index.json`.
   If you used the web editor, CI tells you if anything is wrong.
3. Open a pull request. Once merged, the skill appears in everyone's **Explore** tab.

## Develop

```bash
flutter pub get
flutter run -d macos          # or: -d chrome, -d ios, -d android
flutter test                  # unit + widget tests
dart run tool/build_index.dart          # rebuild skills/index.json
SCREENSHOTS=1 flutter test test/screenshots   # regenerate docs/screenshots
```

macOS and iOS builds need Xcode and CocoaPods; see `flutter doctor`.

```
lib/
├── main.dart                 app + theme, phone-width column on desktop
├── models/skill.dart         Skill → SkillUnit → Lesson → LearnStep | QuizStep | DrillStep
├── services/
│   ├── skill_parser.dart     Markdown → Skill, with line-numbered errors
│   ├── skill_index.dart      builds skills/index.json (pure Dart, used by tool/)
│   └── catalog.dart          bundled + GitHub registry skills, import from URL, share link
├── state/
│   ├── progress.dart         AppData, XP, streaks, spaced repetition, practice planning (pure)
│   └── app_state.dart        Riverpod notifier + SharedPreferences persistence
└── ui/                       shell (tabs), learn/practice/explore/profile tabs,
                              lesson & practice sessions, step views, editor
skills/                       the skill registry (bundled into the app as assets)
tool/build_index.dart         validates skills and regenerates index.json
```
