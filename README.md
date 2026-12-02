# HelpyiOS

The iPhone app and home-screen widgets for a Helpy Obsidian vault. The first widget shows the habits: each tile shows a habit's progress for the day (or week), and a tap adds one, right inside the widget.

- **Data:** the app reads the vault's files on the iPhone. Habit definitions come from `_app/tasks-index.json`, counts from the `habits:` frontmatter of each daily note, and the daily-note layout from the vault's `journal.config.js`. Nothing about a vault lives in this repo.
- **Rules:** `HelpyCore` ports Helpy's `HabitRules` and `HabitIncrementAction`: daily habits wrap at their goal, weekly habits toggle the day 0 ↔ 1, automatic habits are read-only.
- **Build:** GitHub Actions runs the `HelpyCore` tests, generates the project with XcodeGen and builds an unsigned IPA (artifact `Helpy-ipa`).
- **Install:** sign and install the IPA with iloader (Import IPA). Open the app once and pick the vault folder, then add the widget. The app shows when its signature expires; the widget warns in the last two weeks.

Local checks need a Mac: `swift test --package-path HelpyCore`, then `xcodegen generate`.
