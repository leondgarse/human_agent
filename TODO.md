# Human Skills: work board

Features and release work for the app. 1.1.1 is on Google Play's internal testing track (2026-12-24).

## In progress

- [~] **Export and import progress.** All progress as a JSON file, for backup and moving devices. (since 2026-12-24, Google Play app and package naming@Local)
  - Why: progress lives only on the device; changing the app id already left old installs behind.
  - Steps: `AppData.toJsonString` / `fromJsonString` exist; needs file save/pick, validation and a confirm before replacing.

## Next
- [ ] **Reminders.** Local notification for the daily goal and due practice.
  - Steps: notification plugin, permission prompt on Android 13+, a time setting in Profile; check on a real phone.
- [ ] **Practice log per drill.** History of reps, times and notes for each drill, with charts.
  - Why: the Log tab already covers sessions and metrics; drills only save a value when they have a `log` metric.
- [ ] **Inline video player.** Play lesson and drill videos in the app; they open externally now.
- [ ] **Review course design.** Check that each skill in `skills/` builds up logically: lesson order, step size, drills and practice.
  - Why: the owner wants better-structured courses before going public (2026-12-24).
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
