# Human Skills

Learn real-world skills, like freestyle swimming or guitar, in short lessons, then
practise them for real until they stick.

Like an AI agent's `SKILL.md`, every skill is **one Markdown file**. Anyone can
write one and share it with everyone else through this repository.

<p>
  <img src="docs/screenshots/learn.png" width="200" alt="Learning path">
  <img src="docs/screenshots/lesson_learn.png" width="200" alt="Lesson step with video clips">
  <img src="docs/screenshots/today.png" width="200" alt="Today: routines and review">
  <img src="docs/screenshots/log.png" width="200" alt="Training log with trends">
</p>

## How it works

- **Learn**: each skill is a path of units and lessons that unlock in order. A lesson
  is a few steps: **Learn** cards, **Quiz** questions (missed ones come back at the end of
  the lesson) and **Drills** you physically do, with a rep counter or timer. Steps can
  link **video clips** that open at the right second. Not at the pool right now? Tap
  *Later* and the drill waits in Today.
- **Today**: the skill's **routines** (daily and weekly tasks, such as a 5-minute dryland
  routine or two pool sessions a week) and your **review**: every quiz and drill from a
  finished lesson joins a practice deck, you rate each one *Hard / OK / Easy*, and it
  comes back after 1 to 32 days (spaced repetition).
- **Log**: record sessions with the numbers the skill tracks (distance, strokes per
  length, 100 m time…), either while doing a routine or on their own, and watch the
  trends and personal bests.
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
# (video thumbnails are read from build/thumbs/<youtube-id>.jpg if present:
#  curl -o build/thumbs/ID.jpg https://img.youtube.com/vi/ID/mqdefault.jpg)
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
│   ├── progress.dart         AppData, XP, streaks, spaced repetition, routines, training log (pure)
│   └── app_state.dart        Riverpod notifier + SharedPreferences persistence
└── ui/                       shell (tabs), learn/today/log/explore/profile tabs,
                              lesson, practice & routine sessions, step views, video
                              cards, log form, editor
skills/                       the skill registry (bundled into the app as assets)
tool/build_index.dart         validates skills and regenerates index.json
```
