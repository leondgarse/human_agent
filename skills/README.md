# Human Skills

Each `.md` file in this folder is one **human skill**. Like an agent skill, it is a
Markdown file with YAML frontmatter, but it teaches a *person*: swimming, guitar,
cooking, a work habit, anything you can learn in small steps and then practise.

The app lists every skill in [`index.json`](index.json). To share yours, add a file
here and open a pull request (the app's **Share** button opens GitHub's editor with
your file filled in).

## Format

```markdown
---
id: freestyle_swimming          # required: lowercase letters, digits, - or _
name: Freestyle Swimming        # defaults to the "# Title"
description: From floating to 100 m of front crawl.
version: 1                      # bump when you change the skill
author: your-github-name
icon: 🏊
color: "#0EA5E9"
level: beginner                 # beginner | intermediate | advanced
tags: [sports, water]
---

# Freestyle Swimming

Optional intro shown on the skill's detail page.

## Breathing and floating        ← a unit (a section of the path)

Optional unit description.

Check: I can put my face in the water and float.   ← optional, see below

### Exhale underwater            ← a lesson (one node on the path)

#### Learn                       ← a step: Learn, Quiz or Drill
Any Markdown: **bold**, lists, links, ![images](https://…).

#### Quiz
When your face is in the water, you should…
- [ ] Hold your breath
- [x] Breathe out steadily      ← exactly one [x]
- [ ] Breathe in
> Shown after answering: explains the right answer.

#### Drill: Bobbing {reps: 10}
Instructions for something you physically do.
```

### Steps

| Step | What the learner sees |
| --- | --- |
| `#### Learn` (or `Read`, `Tip`) | A card of Markdown. |
| `#### Quiz` (or `Question`) | A multiple-choice question. Wrong answers come back at the end of the lesson. |
| `#### Drill` (or `Practice`, `Exercise`) | Something to do for real, with a rep counter or timer. |

Any step may have a title after a colon: `#### Drill: Push and glide`.
Chinese headings work too: `#### 学习`, `#### 测验`, `#### 练习`.

Drill options go in braces at the end of the heading:

| Option | Example | Meaning |
| --- | --- | --- |
| `reps` | `{reps: 10}` | Repetitions per set (shows a counter). |
| `sets` | `{sets: 3}` | Number of sets. |
| `time` | `{time: 30s}`, `{time: 2m}`, `{time: 1m30s}` | Timer per set. |

### Unit checks

A line starting with `Check:` under a unit heading says what someone can do who
doesn't need the unit. Write it in the first person, as something they could test:

```markdown
## Breathing to the side

Check: I can swim 25 m breathing to the side without lifting my head.
```

Learners who aren't beginners tick these under **My level**. The lessons in ticked
units count as known: they unlock what follows, earn no XP and aren't practised.
Units without a check show their title instead.

### Videos

Put a video clip on any step (or under a lesson heading) with a line of its own that
starts with `▶` (or `Video:`):

```markdown
▶ [Streamline push-off and glide](https://www.youtube.com/watch?v=qxtS-wSi6YQ&t=200s) {to: 4:15}
```

The app shows a thumbnail card. Tapping it opens the video at the URL's `t=` time
(the YouTube app on phones). `{to: 4:15}` marks where the relevant part ends; it is shown,
not enforced. `{from: 1:20}` can replace `t=`. Point to the exact part that shows the
step rather than a whole 30-minute video. On GitHub the line renders as a normal link.

A lesson written as plain text, with no `####` steps, becomes a single Learn card.
A lesson id comes from its title; to keep progress when renaming a lesson, pin it:
`### New title {id: old-title}`.

### Metrics: the training log

Declare what learners can record in the frontmatter:

```yaml
metrics:
  - {id: distance, label: Distance, unit: m, better: higher}
  - {id: t100, label: 100 m time, type: duration, better: lower}
  - {id: effort, label: Effort (1–10)}
```

| Key | Meaning |
| --- | --- |
| `id` | Required. Lowercase letters, digits, - or _. |
| `label` | Shown in the app; defaults to the id. |
| `unit` | Shown after numbers (`m`, `kg`, `bpm`…). |
| `type` | `number` (default) or `duration` (entered as `1:45`, stored in seconds). |
| `better` | `higher` or `lower`: enables personal bests and green "improved" changes. |

A drill can ask for one value after it is done with `{log: <metric id>}`:
`#### Drill: Stroke count {reps: 4, log: strokes}`. Learners can also log sessions
on their own from the **Log** tab.

### Routines: daily and weekly tasks

Not everything fits a lesson path. Training plans, warm-ups and habits go in a final
`## Routines` section (also `## Routine`, `## Training plan`, `## 日常`). Each `###` in
it is a routine:

```markdown
## Routines

### Dryland mobility {every: day}
Five minutes at home.

#### Drill: Shoulder circles {time: 1m}
…

### Pool session {every: week, times: 2, after: side-breathing, log: distance time}
About 40 minutes.

#### Drill: Warm up {time: 5m}
…
```

| Option | Example | Meaning |
| --- | --- | --- |
| `every` | `day` or `week` (default) | The period it repeats in. Weeks start on Monday. |
| `times` | `times: 3` | How many times per period (default 1). |
| `after` | `after: side-breathing` | A lesson id; the routine unlocks when that lesson is done. |
| `log` | `log: distance time` | Metrics to ask for when the routine is logged (space-separated). |

Routines appear in the **Today** tab with this period's progress. Learners can run the
steps one by one (drills get a timer or counter but no Hard/OK/Easy rating), or just
log it as done. Text under a routine heading before its first step is its summary; a
routine without steps is a simple checklist item.

### Practice

Every Quiz and Drill in a finished lesson joins the learner's practice deck. After each
one they rate it **Hard / OK / Easy**, and it comes back after 1, 2, 4, 8 or 16 days
accordingly. So write drills that are worth repeating.

## Checking your file

```bash
dart run tool/build_index.dart   # validates every skill and rebuilds index.json
```
