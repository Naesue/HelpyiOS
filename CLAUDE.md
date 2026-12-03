# CLAUDE.md

The iPhone app and home-screen widgets for the Helpy Obsidian vault. Swift and SwiftUI with WidgetKit and App Intents, built unsigned by CI and signed on the PC with iloader. User-facing text is French; code and comments are English.

## Rule: never replicate Helpy's logic

Helpy (`~/Documents/o1.Projets/Personnels/Helpy`, code in `vault/_app/CustomJS/src/`) owns every domain rule. This repo runs Helpy's code or reads what Helpy publishes. It never re-implements a rule in Swift, not even a "small" one and not as a stopgap.

- **Search Helpy before writing any rule.** Counting, wrapping, toggling, goals, day boundaries, week brackets, daily-note paths, what a frontmatter value means: grep `vault/_app/CustomJS/src` first. If Helpy has it, call it.
- **Call it through the bridge.** `HelpyRuntime` boots Helpy's code in JavaScriptCore from the vault's own sources. Helpy's `ComponentLoader` evaluates the files, and Helpy's `DependencyContainer.bootstrapFor` builds what Helpy's registries (`system/shared.registry.js`, `domain/habit/habit.registry.js`) say the action needs. `HabitBridge` knows the system file paths, those two registries, the name it asks for (`habitIncrementAction`) and the port it supplies (`obsidianHabitAdapter`). It never knows how Helpy builds a service, and never a rule. A new capability means asking the container for another name, never porting a class.
- **The task bridge does the same over Obsidian's own `app`.** `TaskBridge` asks the container for `taskChronoActions` and `sidecarIndex` from the shared, task, sidecar, calendar, habit and agenda registries, and supplies what Obsidian would: `ObsidianApp`'s `app` and `require("obsidian")`, so Helpy's own `services/adapters/obsidian/Vault.js` runs unchanged, plus a log, a console and `crypto.randomUUID`. A tap runs Helpy's `start`, `stop` or `complete`, then Helpy's `sidecarIndex.refresh()` rewrites the index, and the tile redraws from what Helpy published. Its `REACHED_UNDECLARED` lists the names Helpy's code reaches through `window.customJS` without a registry dependency; the Node check fails on a new one.
- **A tile asks Helpy what a field means.** `TaskFieldBridge` boots Helpy's `TaskFieldRules` (`taskFieldRulesClass` from the shared and task registries), so a task without `importance` tints as Helpy's own task rows tint it, never with a Swift default.
- **Or read what Helpy publishes.** `_app/tasks-index.json`, whose contract is Helpy's `vault/_app/sidecar-schema.md`. Assert `schema == 2`.
- **Missing in Helpy? Add it there first**, with Helpy's tests, then call it from here.
- **What Swift owns:**
  - The platform side of a port. `HabitHost` gives Helpy vault files through `NSFileCoordinator`, and `DailyNote` reads and writes the `habits:` frontmatter. That is the job Obsidian's `metadataCache` and `processFrontMatter` do in Helpy's own adapter. `ObsidianApp` and `VaultHost` do the same job for all of Obsidian's `app` that Helpy's task code reaches.
  - The composition roots (`HabitBridge`, `TaskBridge`, `TaskFieldBridge`).
  - Presentation: SwiftUI views, tile order, display names.
  - App-group and bookmark plumbing, and the signing profile.

  A port hands Helpy raw values and lets Helpy decide what they mean: `DailyNote.habitValues` passes a non-number as the text after `name:` (`""` for a nested map), and Helpy counts it as 0.
- **One sanctioned copy:** `Widget/Palette.swift` mirrors Helpy's colours, because SCSS can't run here: `$habit-tones` and the overdue pill (`$pill-variants.overdue` with its `$pill-tone-soften`, `$tone-angle`, `$tone-end-at`, `$tone-ink`) from `_colors-palette.scss`, `$importance-palette` from `_colors-importance.scss`, the paper and ink tokens (`$helpy-paper-*`, `$helpy-ink-*`, `$helpy-ink-muted-light`, `$helpy-ink-muted-dark`, `$helpy-line-*`, `$helpy-rose`) from `_colors-semantic.scss`, and `$neutrals-grey-500`, all under `vault/.obsidian/sass/settings/`. The bridge check compiles each source with Helpy's own Sass and names every value that drifted; its `PALETTE_SOURCES` map lists them, so a new mirrored colour gets an entry there. The fonts in `Widget/Fonts/` are byte-for-byte copies of Helpy's `vault/_app/assets/fonts/`.
- **The bridge check runs from Helpy's pre-commit.** Every Helpy commit that stages CustomJS source runs `scripts/check-helpy-bridge.mjs` against its own vault and fails on a break, so a SCSS-only colour change is caught at the next such commit. Run it here by hand after changing the bridge or `Palette.swift`.

## Commands

| Command | Runs on | What it does |
| --- | --- | --- |
| `swift test --package-path HelpyCore` | Mac, CI | HelpyCore tests |
| `xcodegen generate` | Mac, CI | Generates `Helpy.xcodeproj` from `project.yml` (gitignored) |
| `bash tests/run.sh` | PC, the epic child gate | The bridge check against Helpy main, then requires a green `build.yml` run of `HEAD`. Without one it prints the commands that make one: `git push -u origin HEAD`, `gh workflow run build.yml --ref <branch>`, `gh run watch` |
| `node scripts/check-helpy-bridge.mjs [vault]` | Any machine with Helpy at `../Helpy`; Helpy's pre-commit | Runs `HabitBridge`, and `TaskBridge` over `ObsidianApp` in a bare `vm` context (no console, timers or crypto, like JavaScriptCore), against Helpy's real code: start, stop and done each followed by a refresh, an agent task never in her day, every `window.customJS` name Helpy reaches booted. Notes stay in memory. Also compares `Palette.swift` with Helpy's SCSS through Helpy's Sass |
| `node --jitless scripts/check-helpy-bridge.mjs --timing [vault]` | By hand, after a change to the bridge or a big Helpy change, against her vault with its notes | Only the budget: a boot, a start and a refresh over every note of the vault, cold frontmatter cache, without a JIT as in an iOS widget extension, under 5 s; and the V8 heap that tap grows at its peak, under the extension's 30 MB. That heap is a proxy: JavaScriptCore's footprint is not V8's. `--expose-gc` collects the baseline first. Refuses to run with a JIT |

The Linux PC has no Swift toolchain, so CI is the only Swift check. `.github/workflows/build.yml` runs on every push to `main` (or by hand): it runs the tests, generates the project, renders the widget snapshots and uploads them as `Helpy-snapshots`, then uploads the unsigned IPA as `Helpy-ipa`. The snapshots are the only way to see a tile from the PC.

## Layout

- `HelpyCore/`: Swift package shared by the app and the widget.
  - `HabitVault`: the habit API (`progress()`, `bump(name)`, `isHelpyVault`). `Sidecar` in the same file reads `_app/tasks-index.json`; each reader decodes only its own section, so a task row the habit tile never reads cannot turn it red.
  - `TaskVault`: the task API. `day()` reads her day as Helpy published it (`HelpyDay`, in Helpy's order, nothing filtered or sorted here). `TaskActions` adds `start(path)`, `stop(path)` and `complete(path)`, each one boot of `TaskBridge` that leaves Helpy's republished index for the tiles' next `day()`. Its `cacheFolder` is the app group's.
  - `HelpyRuntime`: the `JSContext` of one composition root. It runs the bridge's boot, calls what it returned, and waits for each promise. JavaScriptCore runs pending promise jobs before a call returns to Swift, and every vault access is synchronous, so a promise still pending is a bug and fails loud. Its habit extension calls `getProgress` and `increment`.
  - `TaskFieldBridge` and `TaskFields`: Helpy's `TaskFieldRules` for a tile, one boot per timeline (`TaskVault.fields()`); `importance(of:)` is the tint level.
  - `ObsidianLink`: a tile's `obsidian://` links, helpy-links' `obsidian://helpy-open-task?uuid=` for a task and `obsidian://helpy-add-task` for the « + ». The widget opens them itself through `OpenURLIntent` (`ObsidianButton`, iOS 18), since a widget `Link` or `widgetURL` only reaches the Helpy app.
  - `HabitBridge` and `TaskBridge`: the JavaScript composition roots, between `// BRIDGE_START` and `// BRIDGE_END` (the Node check extracts them from there). A refresh that returns `null` (Helpy writes the index only off the desktop) throws `indexNotRewritten`.
  - `ObsidianApp`: Obsidian's `app` and `require("obsidian")` for Helpy's code, between `// OBSIDIAN_START` and `// OBSIDIAN_END`. Any member it does not provide throws naming itself; `Notice` is left out on purpose, so `NotificationService` takes its own path for a host without notices.
  - `VaultHost`: the Swift side of `ObsidianApp`, through `VaultFiles`. `Frontmatter` edits top-level one-line keys and keeps every other byte; a list, a map or a multi-line value is refused. `FrontmatterCache` keeps the parsed frontmatter as JSON in the app group, keyed by each note's mtime and size, so a tap parses only the notes that changed.
  - `HabitHost`: the iPhone side of Helpy's habit adapter port (`services/adapters/obsidian/Habit.js`). A Swift error crosses into JavaScript as an exception and comes back as `HelpyError.helpyCodeFailed(message)`. Helpy reads a note, then writes it, in two separate coordinated accesses, as it does in Obsidian.
  - `DailyNote`: line-based `habits:` edits that keep every other byte. It fails loud on YAML shapes it doesn't know.
  - `VaultFiles`, `SharedContainer` (app group `group.<app bundle ID>`, vault bookmark, last habit and task tap failures, the small tile's suggestion index), `SigningProfile`, `HelpyError` (every failure, worded in French for the red tile).
  - `HelpyBuild`: every vault access of `SharedContainer` runs through it, so a failure of Helpy's code reaches the app and the red tile with the date of the phone's Helpy build (`generated` in `_app/CustomJS/dist/bundle.json`): an Obsidian that has not synced yet runs an older Helpy. An unreadable manifest is its own failure.
- `App/`: picks the vault folder, lists and bumps habits, and shows when the signature expires.
- `Widget/`: the habit grid and `BumpHabitIntent`, which bumps a habit inside the widget; the small task tile (`SmallTaskTileView`, `TaskTileProvider`: the chrono started last, else `day.next` at the shown index) and its intents (`TaskIntents`: start, stop, done, « Autre tâche »); the large agenda tile (`AgendaTileView`, `AgendaTileProvider`: `day.timeline` from an hour before now (`TimelineWindow`) with the now line, an event's real hours from `labelStart`/`labelEnd`, the timed tasks after the window folded into « +3 tâches dès 21h30 » (`LaterTasks`), beside `day.late` and `day.noHour` folded into « N de plus », redrawn each quarter hour). Both task tiles load through `DayEntry.load`, which holds the red banner and the stale-day check (`TaskVault.day(on:)`). An event takes its calendar's `_calendarColor` (`DayEvent.calendarColor`), as Helpy's Agenda does, and fails loud without one.
  - `HelpyWidgetBundle.swift` holds `@main` alone, so the snapshot target can compile every other widget file.
  - `Fonts/`: Atkinson Hyperlegible Regular and Bold, Fraunces Medium (`UIAppFonts`), and `HelpyFont`, their names for `Font.custom`.
- `WidgetSnapshots/`: the `HelpyWidgetSnapshots` test target. `SnapshotRenderer.render(name, size:)` draws a view at scale 3, light and dark, into `$SNAPSHOT_DIR/<name>-<light|dark>.png` (CI sets `TEST_RUNNER_SNAPSHOT_DIR`), after registering the bundled fonts and failing when one does not resolve.
- `scripts/check-helpy-bridge.mjs`: the bridge and the palette against a Helpy checkout.

## Conventions

- **Fail loud.** Every failure reaches the widget's red banner or the app's error section. No placeholder data.
- **Swift tests don't test Helpy's rules.** `HabitVaultTests` and `TaskBridgeTests` boot the bridges on stand-in modules (`Fixtures.helpySources`, `Fixtures.taskSources`) with the same loader, registry and port shapes. They cover the bridge, the port and error travel. Helpy's rules are tested in Helpy and by the Node check.
- **Bundle IDs:** iloader requires each extension's ID to be the app's ID plus a suffix. `SharedContainer` relies on `.widgets`.
