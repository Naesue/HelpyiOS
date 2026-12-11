# CLAUDE.md

The iPhone app and home-screen widgets for the Helpy Obsidian vault. Swift and SwiftUI with WidgetKit and App Intents, built unsigned by CI and signed on the PC with iloader. User-facing text is French; code and comments are English.

## Rule: never replicate Helpy's logic

Helpy (`~/Documents/o1.Projets/Personnels/Helpy`, code in `src/`) owns every domain rule. This repo runs Helpy's code or reads what Helpy publishes. It never re-implements a rule in Swift, not even a "small" one and not as a stopgap.

- **Search Helpy before writing any rule.** Counting, wrapping, toggling, goals, day boundaries, week brackets, daily-note paths, what a frontmatter value means: grep Helpy's `src/` first. If Helpy has it, call it.
- **Call it through the bridge.** Helpy builds `src/ios-bridge/index.js` into the vault's `_app/helpy-ios-bridge.js`, one script that declares the global `HelpyIOSBridge`. `HelpyRuntime` evaluates it in JavaScriptCore and calls one of its functions. `HabitBridge` asks `createHabitBridge(host)` for Helpy's `HabitIncrementAction` over the port it supplies (`HabitHost`: `sidecar`, `read`, `exists`, `writeHabit`). It knows the bundle's path and the function's name, never how Helpy builds a service, and never a rule. A new capability means a new function in Helpy's `src/ios-bridge/index.js`, never porting a class.
- **The task bridge does the same over Obsidian's own `app`.** `TaskBridge` asks `createTaskBridge(obsidian, platform)`, which wires Helpy's `taskChronoActions` and `sidecarIndex` with the tap's own subgraph (Helpy's `src/ios-bridge/TaskTapGraph.js`), not the composition root Obsidian boots. It supplies what Obsidian would: `ObsidianApp`'s `app` and `require("obsidian")`, so Helpy's own vault adapter runs unchanged, plus a log, a console and `crypto.randomUUID`. A tap runs Helpy's `start`, `stop` or `complete`, then Helpy's `sidecarIndex.refresh()` rewrites the index, and the tile redraws from what Helpy published. JavaScriptCore has no `window`, so a reach for `window.customJS` finds nothing; the Node check fails on one.
- **A tile asks Helpy what a field means.** `TaskFieldBridge` asks `createTaskFieldBridge()` for Helpy's `TaskFieldRules`, so a task without `importance` tints as Helpy's own task rows tint it, never with a Swift default.
- **Or read what Helpy publishes.** `_app/.sidecar/tasks-index.json`, whose contract is Helpy's `vault/_app/sidecar-schema.md`. Assert `schema == 2`.
- **Missing in Helpy? Add it there first**, with Helpy's tests, then call it from here.
- **What Swift owns:**
  - The platform side of a port. `HabitHost` gives Helpy vault files through `NSFileCoordinator`, and `DailyNote` writes a habit's count into the `habits:` frontmatter. That is the job Obsidian's `metadataCache` and `processFrontMatter` do in Helpy's own adapter. `ObsidianApp` and `VaultHost` do the same job for all of Obsidian's `app` that Helpy's task code reaches.
  - The scripts that load Helpy's bundle and call its bridges (`HabitBridge`, `TaskBridge`, `TaskFieldBridge`).
  - Presentation: SwiftUI views, tile order, display names.
  - App-group and bookmark plumbing, and the signing profile.

  A port hands Helpy raw text and lets Helpy decide what it means: Helpy parses a daily note's `habits:` itself, with its own YAML reader, so Anki's nested study record reaches `AnkiRules` whole and counts as Helpy counts it (0.5 for a half day). A habit's count is therefore a number, not always a whole one.
- **One sanctioned copy:** `Widget/Palette.swift` mirrors Helpy's colours, because SCSS can't run here: `$habit-tones` and the overdue pill (`$pill-variants.overdue` with its `$pill-tone-soften`, `$tone-angle`, `$tone-end-at`, `$tone-ink`) from `_colors-palette.scss`, `$importance-palette` from `_colors-importance.scss`, the paper and ink tokens (`$helpy-paper-*`, `$helpy-ink-*`, `$helpy-ink-muted-light`, `$helpy-line-*`, `$helpy-rose`) from `_colors-semantic.scss`, and `$neutrals-grey-500`, all under `vault/.obsidian/sass/settings/`. The bridge check compiles each source with Helpy's own Sass and names every value that drifted; its `PALETTE_SOURCES` map lists them, so a new mirrored colour gets an entry there. The fonts in `Widget/Fonts/` are byte-for-byte copies of Helpy's `vault/_app/assets/fonts/`.
- **The bridge check runs from Helpy's pre-commit.** Every Helpy commit that stages CustomJS source runs `scripts/check-helpy-bridge.mjs` against its own vault and fails on a break, so a SCSS-only colour change is caught at the next such commit. Run it here by hand after changing the bridge or `Palette.swift`.

## Commands

| Command | Runs on | What it does |
| --- | --- | --- |
| `swift test --package-path HelpyCore` | Mac, CI | HelpyCore tests |
| `xcodegen generate` | Mac, CI | Generates `Helpy.xcodeproj` from `project.yml` (gitignored) |
| `bash tests/run.sh` | PC, the epic child gate | The bridge check against Helpy main, then requires a green `build.yml` run of `HEAD`. Without one it prints the commands that make one: `git push -u origin HEAD`, `gh workflow run build.yml --ref <branch>`, `gh run watch` |
| `node scripts/check-helpy-bridge.mjs [vault]` | Any machine with Helpy at `../Helpy`; Helpy's pre-commit | Runs `HabitBridge`, `TaskFieldBridge`, and `TaskBridge` over `ObsidianApp` in a bare `vm` context (no console, timers, crypto or window, like JavaScriptCore), against the vault's real `_app/helpy-ios-bridge.js` (built by Helpy's `npm run bundle`, carried to the phone by Obsidian Sync) and the paths in Helpy's `src/` configs: start, stop and done each followed by a refresh, an agent task never in her day, no reach for `window.customJS` and no CustomJS file read. Notes stay in memory. Also compares `Palette.swift` with Helpy's SCSS through Helpy's Sass |
| `node --jitless scripts/check-helpy-bridge.mjs --timing [vault]` | By hand, after a change to the bridge or a big Helpy change | Only the budget: a boot, a start and a refresh over every note of the vault, cold frontmatter cache, without a JIT as in an iOS widget extension, under 5 s. Refuses to run with a JIT |
| `HELPY_PHONE_UDID=<udid> bash scripts/install-phone.sh [commit]` | PC, the phone plugged in by USB, iloader logged in once | Installs the commit's green `build.yml` IPA (default `origin/main`) with no click: `tools/phone-install`, built by `phone-install.yml`, signs with the Apple ID, certificate and anisette identity iloader keeps in the keyring. Asks for a 2FA code only in a terminal |

The Linux PC has no Swift toolchain, so CI is the only Swift check. `.github/workflows/build.yml` runs on every push to `main` (or by hand): it runs the tests, generates the project, renders the widget snapshots and uploads them as `Helpy-snapshots`, then uploads the unsigned IPA as `Helpy-ipa`. The snapshots are the only way to see a tile from the PC.

## Layout

- `HelpyCore/`: Swift package shared by the app and the widget.
  - `HabitVault`: the habit API (`progress()`, `bump(name)`, `tap(name)`, `isHelpyVault`). `tap` is a tile's tap: it asks Helpy's `isAutomatic` first, so a tap on a habit Helpy fills itself (Anki's) writes nothing and only redraws the widget. `Sidecar` in the same file reads `_app/.sidecar/tasks-index.json`.
  - `TaskVault`: the task API. `day()` reads her day as Helpy published it (`HelpyDay`, in Helpy's order, nothing filtered or sorted here). `TaskActions` adds `start(path)`, `stop(path)` and `complete(path)`, each one boot of `TaskBridge` that returns the republished day. Its `cacheFolder` is the app group's.
  - `HelpyRuntime`: the `JSContext` of one bridge. It runs the bridge's boot, calls what it returned, and waits for each promise. JavaScriptCore runs pending promise jobs before a call returns to Swift, and every vault access is synchronous, so a promise still pending is a bug and fails loud. Its habit extension calls `getProgress`, `increment` and `isAutomatic`.
  - `TaskFieldBridge` and `TaskFields`: Helpy's `TaskFieldRules` for a tile, one boot per timeline (`TaskVault.fields()`); `importance(of:)` is the tint level.
  - `ObsidianLink`: a tile's link to Obsidian, `helpy://obsidian?url=<obsidian:// URL>`, which the app forwards (iOS 17 has no `OpenURLIntent`), and helpy-links' `obsidian://helpy-open-task?uuid=` for a task.
  - `HabitBridge` and `TaskBridge`: the scripts that evaluate `_app/helpy-ios-bridge.js` and call its bridge, between `// BRIDGE_START` and `// BRIDGE_END` (the Node check extracts them from there). A refresh that returns `null` (Helpy writes the index only off the desktop) throws `indexNotRewritten`.
  - `ObsidianApp`: Obsidian's `app` and `require("obsidian")` for Helpy's code, between `// OBSIDIAN_START` and `// OBSIDIAN_END`. Any member it does not provide throws naming itself; `Notice` is left out on purpose, so `NotificationService` takes its own path for a host without notices. It parses frontmatter with the bundle's `HelpyIOSBridge.yaml`, Helpy's own js-yaml.
  - `VaultHost`: the Swift side of `ObsidianApp`, through `VaultFiles`. `Frontmatter` edits top-level one-line keys and keeps every other byte; a list, a map or a multi-line value is refused. `FrontmatterCache` keeps the parsed frontmatter as JSON in the app group, keyed by each note's mtime and size, so a tap parses only the notes that changed.
  - `HabitHost`: the iPhone side of Helpy's habit adapter port (`createHabitBridge`'s `host`). A Swift error crosses into JavaScript as an exception and comes back as `HelpyError.helpyCodeFailed(message)`. Helpy reads a note, then writes it, in two separate coordinated accesses, as it does in Obsidian.
  - `DailyNote`: line-based `habits:` edits that keep every other byte. It fails loud on YAML shapes it doesn't know.
  - `VaultFiles`, `SharedContainer` (app group `group.<app bundle ID>`, vault bookmark, last habit and task tap failures, the small tile's suggestion index), `SigningProfile`, `HelpyError` (every failure, worded in French for the red tile).
- `App/`: picks the vault folder, lists and bumps habits, shows when the signature expires, and forwards a tile's `helpy://obsidian` link to Obsidian.
- `Widget/`: the habit grid and `BumpHabitIntent`, which runs `HabitVault.tap` inside the widget; the small task tile (`SmallTaskTileView`, `TaskTileProvider`: the chrono started last, else `day.next` at the shown index) and its intents (`TaskIntents`: start, stop, done, « Autre tâche »); the large agenda tile (`AgendaTileView`, `AgendaTileProvider`: `day.timeline` from the hour before now with the now line, beside `day.late` and `day.noHour` folded into « N de plus », redrawn each quarter hour). `ListFold` fills the column row by row; each row's slot (`RowSlot`) is one line or two by its title measured with the real font, since a widget cannot measure a SwiftUI row. Both task tiles load through `DayEntry.load`, which holds the red banner and the stale-day check (`TaskVault.day(on:)`). An event takes its calendar's `_calendarColor` (`DayEvent.calendarColor`), as Helpy's Agenda does, and fails loud without one.
  - `HelpyWidgetBundle.swift` holds `@main` alone, so the snapshot target can compile every other widget file.
  - `Fonts/`: Atkinson Hyperlegible Regular and Bold, Fraunces Medium (`UIAppFonts`), and `HelpyFont`, their names for `Font.custom`.
- `WidgetSnapshots/`: the `HelpyWidgetSnapshots` test target. `SnapshotRenderer.render(name, size:)` draws a view at scale 3, light and dark, into `$SNAPSHOT_DIR/<name>-<light|dark>.png` (CI sets `TEST_RUNNER_SNAPSHOT_DIR`), after registering the bundled fonts and failing when one does not resolve.
- `scripts/check-helpy-bridge.mjs`: the bridge and the palette against a Helpy checkout.
- `tools/phone-install/`: a Rust tool over `isideload`, the library iloader is built on, with iloader 2.4.3's settings and `Cargo.lock`, so it reuses iloader's certificate instead of making one. CI builds it (`.github/workflows/phone-install.yml`); `scripts/install-phone.sh` runs it.

## Conventions

- **Fail loud.** Every failure reaches the widget's red banner or the app's error section. No placeholder data.
- **Swift tests don't test Helpy's rules.** `HabitVaultTests`, `TaskBridgeTests` and `TaskFieldsTests` boot the bridges on a stand-in bundle (`Fixtures.bridge`) with the same global, functions and port shapes. They cover the bridge, the port and error travel. Helpy's rules are tested in Helpy and by the Node check.
- **Bundle IDs:** iloader requires each extension's ID to be the app's ID plus a suffix. `SharedContainer` relies on `.widgets`.
