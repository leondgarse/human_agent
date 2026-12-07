# Human Agent Protocol

A Flutter app that treats you as an AI agent executing real-world skills. Define skills in Markdown, check off tasks, and track **Wisdom**, **Strength**, and **Endurance** as you level up.

## What it does

- **Skills** = structured protocols (e.g. "Gym Workout", "Work Life Balance")
- **Tasks** = individual steps inside each skill, each with an XP reward and a schedule type
- **Repeating tasks** = `repeat:N` creates N individually-checkable instances per week or day
- **Due times** = `due:HH:MM` shows a time badge and a one-tap "Add to Google Calendar" button
- **Three metrics**: Wisdom (cognitive), Strength (physical), Endurance (consistency)
- **Daily Daemon**: if your morning routine isn't done by 7:30 AM, all XP gains are reduced to ×0.8 for the day

## Task schedule types

| Type | Behaviour |
|---|---|
| ONE-OFF | Completed once, stays done forever |
| DAILY | Must be re-done each calendar day |
| WEEKLY | Must be re-done each Mon–Sun week |

## Skill Markdown format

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

A short description.

- [ ] Task one {points:5}
- [ ] Daily task {points:10, type:daily}
- [ ] Daily with alarm {points:10, type:daily, due:08:30}
- [ ] Weekly task {points:5, type:weekly}
- [ ] Weekly ×3 sessions {points:10, type:weekly, repeat:3}
```

Supported `target_metrics` keys: `wisdom`, `strength`, `endurance`.

`repeat:N` — splits the task into N individually-checkable rows (e.g. 3 gym sessions per week).
`due:HH:MM` — shows a clock badge on the row and an icon to open Google Calendar with a recurring event.

## Built-in skills

| File | ID | Focus |
|---|---|---|
| `morning_routine.md` | `morning_routine_v1` | Daily boot sequence (Endurance) |
| `gym_workout.md` | `gym_workout_v1` | 3× weekly gym sessions (Strength) |
| `deploy_openclaw.md` | `openclaw_v1` | One-off project deployment (Wisdom+Endurance) |
| `work_life_balance.md` | `work_life_balance_v1` | Daily focus + weekly lifestyle habits (Wisdom+Endurance) |

## Running

```bash
flutter run -d linux     # Linux desktop
flutter run -d android   # Android
flutter run -d chrome    # Web
flutter build apk        # Release APK
flutter test             # Tests
```

## Project structure

```
lib/
├── main.dart                              # App entry point
├── models/skill_profile.dart              # SkillProfile, SkillTask (repeatCount, dueTime)
├── services/markdown_parser_service.dart  # YAML frontmatter + task regex parser
├── state/human_agent_state.dart           # AsyncNotifier, HumanMetrics, SharedPreferences
└── ui/mission_control.dart                # All UI widgets + launchCalendarUrl()

assets/skills/
├── morning_routine.md
├── gym_workout.md
├── deploy_openclaw.md
└── work_life_balance.md
```
