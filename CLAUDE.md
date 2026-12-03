# CLAUDE.md

The iPhone app and home-screen widgets for the Helpy Obsidian vault. Swift and SwiftUI with WidgetKit and App Intents, built unsigned by CI and signed on the PC with iloader. User-facing text is French; code and comments are English.

## Rule: never replicate Helpy's logic

Helpy (`~/Documents/o1.Projets/Personnels/Helpy`, code in `vault/_app/CustomJS/src/`) owns every domain rule. This repo runs Helpy's code or reads what Helpy publishes. It never re-implements a rule in Swift, not even a "small" one and not as a stopgap.

- **Search Helpy before writing any rule.** Counting, wrapping, toggling, goals, day boundaries, week brackets, daily-note paths, what a frontmatter value means: grep `vault/_app/CustomJS/src` first. If Helpy has it, call it.
- **Call it through the bridge.** `HelpyRuntime` boots Helpy's code in JavaScriptCore from the vault's own sources. Helpy's `ComponentLoader` evaluates the files, and Helpy's `DependencyContainer.bootstrapFor` builds what Helpy's registries (`system/shared.registry.js`, `domain/habit/habit.registry.js`) say the action needs. `HabitBridge` knows the system file paths, those two registries, the name it asks for (`habitIncrementAction`) and the port it supplies (`obsidianHabitAdapter`). It never knows how Helpy builds a service, and never a rule. A new capability means asking the container for another name, never porting a class.
- **Or read what Helpy publishes.** `_app/tasks-index.json`, whose contract is Helpy's `vault/_app/sidecar-schema.md`. Assert `schema == 2`.
- **Missing in Helpy? Add it there first**, with Helpy's tests, then call it from here.
- **What Swift owns:**
  - The platform side of a port. `HabitHost` gives Helpy vault files through `NSFileCoordinator`, and `DailyNote` reads and writes the `habits:` frontmatter. That is the job Obsidian's `metadataCache` and `processFrontMatter` do in Helpy's own adapter.
  - The composition root (`HabitBridge`).
  - Presentation: SwiftUI views, tile order, display names.
  - App-group and bookmark plumbing, and the signing profile.

  A port hands Helpy raw values and lets Helpy decide what they mean: `DailyNote.habitValues` passes a non-number as the text after `name:` (`""` for a nested map), and Helpy counts it as 0.
- **One sanctioned copy:** `Widget/Palette.swift` mirrors Helpy's colours, because SCSS can't run here: `$habit-tones` and the overdue pill (`$pill-variants.overdue` with its `$pill-tone-soften`, `$tone-angle`, `$tone-end-at`, `$tone-ink`) from `_colors-palette.scss`, `$importance-palette` from `_colors-importance.scss`, the paper and ink tokens (`$helpy-paper-*`, `$helpy-ink-*`, `$helpy-ink-muted-light`, `$helpy-line-*`, `$helpy-rose`) from `_colors-semantic.scss`, and `$neutrals-grey-500`, all under `vault/.obsidian/sass/settings/`. The bridge check compiles each source with Helpy's own Sass and names every value that drifted; its `PALETTE_SOURCES` map lists them, so a new mirrored colour gets an entry there. The fonts in `Widget/Fonts/` are byte-for-byte copies of Helpy's `vault/_app/assets/fonts/`.
- **The bridge check runs from Helpy's pre-commit.** Every Helpy commit that stages CustomJS source runs `scripts/check-helpy-bridge.mjs` against its own vault and fails on a break, so a SCSS-only colour change is caught at the next such commit. Run it here by hand after changing the bridge or `Palette.swift`.

## Commands

| Command | Runs on | What it does |
| --- | --- | --- |
| `swift test --package-path HelpyCore` | Mac, CI | HelpyCore tests |
| `xcodegen generate` | Mac, CI | Generates `Helpy.xcodeproj` from `project.yml` (gitignored) |
| `bash tests/run.sh` | PC, the epic child gate | The bridge check against Helpy main, then requires a green `build.yml` run of `HEAD`. Without one it prints the commands that make one: `git push -u origin HEAD`, `gh workflow run build.yml --ref <branch>`, `gh run watch` |
| `node scripts/check-helpy-bridge.mjs [vault]` | Any machine with Helpy at `../Helpy`; Helpy's pre-commit | Runs `HabitBridge` against Helpy's real code (notes stay in memory), and compares `Palette.swift` with Helpy's SCSS through Helpy's Sass |

The Linux PC has no Swift toolchain, so CI is the only Swift check. `.github/workflows/build.yml` runs on every push to `main` (or by hand): it runs the tests, generates the project, renders the widget snapshots and uploads them as `Helpy-snapshots`, then uploads the unsigned IPA as `Helpy-ipa`. The snapshots are the only way to see a tile from the PC.

## Layout

- `HelpyCore/`: Swift package shared by the app and the widget.
  - `HabitVault`: the public API (`progress()`, `bump(name)`, `isHelpyVault`). `Sidecar` in the same file reads `_app/tasks-index.json`.
  - `HelpyRuntime`: the `JSContext`. It boots Helpy's action through `HabitBridge`, calls `getProgress` and `increment`, and waits for their promises. JavaScriptCore runs pending promise jobs before a call returns to Swift, and every vault access is synchronous, so a promise still pending is a bug and fails loud.
  - `HabitBridge`: the JavaScript composition root, between `// BRIDGE_START` and `// BRIDGE_END` (the Node check extracts it from there).
  - `HabitHost`: the iPhone side of Helpy's habit adapter port (`services/adapters/obsidian/Habit.js`). A Swift error crosses into JavaScript as an exception and comes back as `HelpyError.helpyCodeFailed(message)`. Helpy reads a note, then writes it, in two separate coordinated accesses, as it does in Obsidian.
  - `DailyNote`: line-based `habits:` edits that keep every other byte. It fails loud on YAML shapes it doesn't know.
  - `VaultFiles`, `SharedContainer` (app group `group.<app bundle ID>`, vault bookmark, last tap failure), `SigningProfile`, `HelpyError` (every failure, worded in French for the red tile).
- `App/`: picks the vault folder, lists and bumps habits, shows when the signature expires.
- `Widget/`: the habit grid and `BumpHabitIntent`, which bumps a habit inside the widget.
  - `HelpyWidgetBundle.swift` holds `@main` alone, so the snapshot target can compile every other widget file.
  - `Fonts/`: Atkinson Hyperlegible Regular and Bold, Fraunces Medium (`UIAppFonts`), and `HelpyFont`, their names for `Font.custom`.
- `WidgetSnapshots/`: the `HelpyWidgetSnapshots` test target. `SnapshotRenderer.render(name, size:)` draws a view at scale 3, light and dark, into `$SNAPSHOT_DIR/<name>-<light|dark>.png` (CI sets `TEST_RUNNER_SNAPSHOT_DIR`), after registering the bundled fonts and failing when one does not resolve.
- `scripts/check-helpy-bridge.mjs`: the bridge and the palette against a Helpy checkout.

## Conventions

- **Fail loud.** Every failure reaches the widget's red banner or the app's error section. No placeholder data.
- **Swift tests don't test Helpy's rules.** `HabitVaultTests` boot the bridge on stand-in modules (`Fixtures.helpySources`) with the same loader, registry and port shapes. They cover the bridge, the port and error travel. Helpy's rules are tested in Helpy and by the Node check.
- **Bundle IDs:** iloader requires each extension's ID to be the app's ID plus a suffix. `SharedContainer` relies on `.widgets`.
