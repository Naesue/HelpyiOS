# HelpyiOS

The iPhone app and home-screen widgets for a Helpy Obsidian vault. The first widget shows the habits: each tile shows a habit's progress for the day (or week), and a tap adds one, right inside the widget.

- **Data:** the app reads the vault's files on the iPhone. Habit definitions come from `_app/tasks-index.json`, counts from the `habits:` frontmatter of each daily note. Nothing about a vault lives in this repo.
- **Rules:** none live here. `HelpyCore` runs Helpy's own `HabitIncrementAction` from the vault's CustomJS sources in JavaScriptCore, loaded by Helpy's `ComponentLoader` and built by Helpy's `DependencyContainer` from its registries. Daily wrap, weekly toggle, late day starts and daily-note paths all stay Helpy's; the iPhone only supplies the files.
- **Build:** GitHub Actions runs the `HelpyCore` tests, generates the project with XcodeGen and builds an unsigned IPA (artifact `Helpy-ipa`).
- **Install:** sign and install the IPA with iloader (Import IPA). Open the app once and pick the vault folder, then add the widget. The app shows when its signature expires; the widget warns in the last two weeks.

Local checks need a Mac: `swift test --package-path HelpyCore`, then `xcodegen generate`. Next to a Helpy checkout, `node scripts/check-helpy-bridge.mjs` runs the bridge against Helpy's real code on any machine.
