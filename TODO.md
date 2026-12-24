# Human Skills: work board

Features and release work for the app. Releases go to Google Play's internal testing track; the latest is the newest `v*` tag.

## In progress

## Next
- [ ] **Inline video player.** Play lesson and drill videos in the app; they open externally now.
- [ ] **Structured skill editor.** Forms for units, lessons and steps, next to the Markdown editor.

## Later
- [ ] **Draft the Play store listing.** Privacy policy, store description, data safety answers, content rating notes, screenshots, 1024x500 feature graphic.
  - Why: needed before a closed test or public release.
- [ ] **Ratings and download counts.** For community skills; needs a small backend or GitHub reactions.
- [ ] **Skill folders.** `skills/<id>/SKILL.md` + images, for skills with their own pictures.
- [ ] **Translations.** `name.zh`, per-locale skill files.
- [ ] **Sound effects and confetti.** On lesson complete, respecting reduce-motion.
- [ ] **Dark theme.**
- [ ] **App name and Linux icon.** "Human Skills" on all platforms, and an icon on Linux. The Linux application id still says human_agent_protocol; changing it moves saved progress.

## Done

- [x] **Practice log per drill.** History of reps, times and notes for each drill, with charts. — 1.4.0; still to confirm on the owner's phone (2026-12-24)
  - Why: the Log tab already covers sessions and metrics; drills only save a value when they have a `log` metric.
- [x] **Reminders.** Local notification for the daily goal and due practice. — 1.3.0; still to confirm on the owner's phone (2026-12-24)
  - Steps: notification plugin, permission prompt on Android 13+, a time setting in Profile; check on a real phone.
- [x] **Export and import progress.** All progress as a JSON file, for backup and moving devices. — 1.2.0, commit 651b62c, tested on the owner's phone (2026-12-24)
  - Why: progress lives only on the device; changing the app id already left old installs behind.
  - Steps: `AppData.toJsonString` / `fromJsonString` exist; needs file save/pick, validation and a confirm before replacing.
- [x] **Fix the bundled courses.** Freestyle: full-length swims and the endurance routine come before the arm stroke; add "first full length" and "find your weak spot" lessons. Guitar, Gym, Morning Routine and Work-Life Balance need routines; Gym needs strength progression. — commit e3ed1f8, released in 1.2.0 (2026-12-24)
- [x] **Create a course with AI.** Same flow from a goal, level, time per week and equipment. — commit ca2373a, released in 1.2.0 (2026-12-24)
- [x] **Adapt a course with AI.** The app builds a prompt from the course and what the learner says is different; they paste it into any AI app and paste the result back. — commit ca2373a, released in 1.2.0 (2026-12-24)
  - Why: same skill, different equipment or level, e.g. Latte Art with a handheld milk frother instead of a steam wand.
  - Steps: save as the learner's own copy (course updates must not overwrite it), keep lesson ids and progress, check and preview, "fix this" prompt on errors, no invented video links.
- [x] **Start at your level.** A "can you do this?" check per unit picks the first lesson; "I already know this" on any lesson. — commit c24cfac, released in 1.2.0 (2026-12-24)
  - Why: lessons unlock strictly in order, so someone with basics must click through all of them.
  - Known lessons unlock what follows, earn no XP and stay out of the practice deck.

