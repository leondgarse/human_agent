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

A lesson written as plain text, with no `####` steps, becomes a single Learn card.
A lesson id comes from its title; to keep progress when renaming a lesson, pin it:
`### New title {id: old-title}`.

### Practice

Every Quiz and Drill in a finished lesson joins the learner's practice deck. After each
one they rate it **Hard / OK / Easy**, and it comes back after 1, 2, 4, 8 or 16 days
accordingly. So write drills that are worth repeating.

## Checking your file

```bash
dart run tool/build_index.dart   # validates every skill and rebuilds index.json
```
