# HelpyiOS

The iPhone app and home-screen widgets for a Helpy Obsidian vault. The first widget shows the habits: each tile shows a habit's progress for the day (or week), and a tap adds one, right inside the widget.

- **Data:** the app reads the vault's files on the iPhone. Habit definitions come from `_app/.sidecar/tasks-index.json`, counts from the `habits:` frontmatter of each daily note. Nothing about a vault lives in this repo.
- **Rules:** none live here. `HelpyCore` runs Helpy's own code in JavaScriptCore from the vault's `_app/helpy-ios-bridge.js`, the bundle Helpy builds for the iPhone. Daily wrap, weekly toggle, late day starts and daily-note paths all stay Helpy's; the iPhone only supplies the files.
- **Build:** GitHub Actions runs the `HelpyCore` tests, generates the project with XcodeGen and builds an unsigned IPA (artifact `Helpy-ipa`).
- **Install:** sign and install the IPA with iloader (Import IPA). Open the app once and pick the vault folder, then add the widget. The app shows when its signature expires; the widget warns in the last two weeks.

## Raccourci Rappels

Every « Rappel » of a Helpy task rings as an Apple reminder in the « Helpy » list. The app writes one reminder per task for its normal rappels; an urgent rappel is its own Urgent reminder, which only Shortcuts can create. The PC writes the same list through iCloud (Helpy's `ReminderCloudWriter`); both apply Helpy's one diff, so a phone whose vault is behind never undoes a PC change. A reminder ticked in Rappels marks its task done at the next sync. A task edit that leaves its rappels alone only rewrites the key line of its reminders, in place, so one already delivered or snoozed stays as it is.

The sync runs each time the app opens, and through the action « Synchroniser les rappels », which this personal automation runs each time Obsidian closes:

1. Raccourcis → Automatisation → « Nouvelle automatisation » → App: « Obsidian », « Est fermée », « Exécuter immédiatement ».
2. « Synchroniser les rappels » (Helpy): the urgent rappels still to create.
3. « Répéter pour chaque élément » over its result.
4. In the loop, « Nouveau rappel »: title « Titre », list « Helpy », alert « À l'heure » at « Moment », Urgent on, priority « Élevée » (`!!!`), URL « Lien », notes « Clé ». Even a date-only urgent rappel carries a concrete time (`09:00`), so no all-day branch is needed.

Normal reminders carry the `obsidian://helpy-open-task` link on line 1 of their notes above the key line (EventKit's `EKReminder.url` is ignored by iOS Reminders), while Urgent reminders attach it via the Shortcut's URL (`Lien`) pill so it is not shown twice. The key line is how the next sync finds the reminder again: without it, the sync takes the reminder for one of hers and lists the rappel once more. The first sync asks for access to Reminders; a refusal shows in the app's « Erreur » section and as the Shortcut's error. The sync the app runs when it opens leaves urgent rappels to the Shortcut, and a task whose rappel Helpy cannot read shows in « Erreur » while the others sync.

Local checks need a Mac: `swift test --package-path HelpyCore`, then `xcodegen generate`. Next to a Helpy checkout, `node scripts/check-helpy-bridge.mjs` runs the bridge against Helpy's real code on any machine.
