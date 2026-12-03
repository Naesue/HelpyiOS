import Foundation
@testable import HelpyCore

enum Fixtures {
    static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Paris")!
        return calendar
    }()

    static func date(_ year: Int, _ month: Int, _ day: Int, _ hour: Int = 12, _ minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
    }

    static let definitionsJSON = """
    [
      {"name": "reading", "icon": "📖", "count": 2, "frequency": "daily"},
      {"name": "stretch", "icon": "🧘", "count": 2, "frequency": "weekly"},
      {"name": "cards", "icon": "🃏", "count": 1, "auto": true, "day_start_hour": 4}
    ]
    """

    /// Today's rows, as Helpy's `vault/_app/sidecar-schema.md` lists them: the frontmatter spread,
    /// identity fields and `_*` fields, of which the tiles read only a few. A row's `importance` is
    /// her note's, which the tiles never read: they take the level Helpy published on the day's item.
    static let dayTasks: [[String: Any]] = [
        ["path": "Tâches/write.md", "basename": "write", "name": "Écrire", "importance": 3, "status": "doing",
         "_priority": 7, "_sessionCount": 2, "_closedTotalMs": 1_200_000, "_openStart": "2026-12-03T09:29:34.000Z"],
        ["path": "Tâches/read.md", "basename": "read", "name": "Lire", "importance": 1, "status": "doing",
         "_sessionCount": 1, "_closedTotalMs": 0, "_openStart": "2026-12-03T10:00:46+01:00"],
        ["path": "Tâches/paint.md", "basename": "paint", "name": "Peindre", "status": "doing",
         "_sessionCount": 2, "_closedTotalMs": 3_900_000, "_openStart": NSNull(), "_pausedWorkedMinutes": 65.5],
        ["path": "Tâches/wash.md", "basename": "wash", "name": "Lessive", "status": "doing"],
        ["path": "Tâches/call.md", "basename": "call", "name": "Appeler", "importance": 2, "status": "todo", "scheduled": "2026-12-03"],
        ["path": "Tâches/file.md", "basename": "file", "name": "Classer", "status": "todo", "due": "2026-12-03", "dueCountdown": "dernier jour"],
        ["path": "Tâches/late.md", "basename": "late", "name": "Rendre", "importance": 4, "status": "todo", "due": "2026-12-01"],
        ["path": "Tâches/span.md", "basename": "span", "name": "Trier", "importance": 3, "status": "todo",
         "scheduled": "2026-11-30", "due": "2026-12-06", "dueCountdown": "pendant 3 jours"],
    ]

    /// A note whose `name: 2024` YAML reads as a number, spread as is into its row.
    static let numericNameTask: [String: Any] = ["path": "Tâches/2024.md", "basename": "2024", "name": 2024, "status": "todo"]

    static let dayEvents: [[String: Any]] = [
        ["path": "Calendrier/dentiste.md", "basename": "dentiste", "name": "Dentiste", "start": "2026-12-03", "_calendarColor": "#039be5"],
    ]

    /// Lists in an order no Swift sort would give, so a test can tell Helpy's order is kept. Each
    /// task item's `importance` differs from its row's where it can (`file.md` has none), so a
    /// test can tell which one the reader took.
    static let day: [String: Any] = [
        "timeline": [
            ["path": "Calendrier/dentiste.md", "kind": "event", "start": 540, "end": 600, "labelStart": 540, "labelEnd": 600, "col": 0, "n": 2],
            // Ten minutes, drawn as Helpy's 25.
            ["path": "Tâches/call.md", "kind": "task", "start": 570, "end": 595, "labelStart": 570, "labelEnd": 580, "col": 1, "n": 2,
             "importance": 0, "lateAt": 570],
        ] as [[String: Any]],
        "noHour": [["path": "Tâches/file.md", "kind": "task", "importance": 1], ["path": "Tâches/write.md", "kind": "task", "importance": 2]]
            as [[String: Any]],
        "late": [["path": "Tâches/late.md", "daysLate": 2, "importance": 4]] as [[String: Any]],
        "continue": [["path": "Tâches/span.md", "importance": 3, "due": "2026-12-06", "duringLabel": "3 jours", "duringTier": "fresh"]] as [[String: Any]],
        "next": [
            ["path": "Tâches/file.md", "start": NSNull(), "daysLate": NSNull(), "importance": 1, "section": "today", "lateBlock": NSNull(), "pills": [] as [Any]],
            ["path": "Tâches/late.md", "start": NSNull(), "daysLate": 2, "importance": 4, "section": "late", "lateBlock": "2–3 jours", "pills": [] as [Any]],
            ["path": "Tâches/span.md", "start": NSNull(), "daysLate": NSNull(), "importance": 3, "section": "continue", "lateBlock": NSNull(),
             "pills": [["icon": "deskclock.fill", "label": "3 jours", "tier": "fresh"]]],
            ["path": "Tâches/call.md", "start": 570, "daysLate": NSNull(), "importance": 0, "section": NSNull(), "lateBlock": NSNull(),
             "pills": [["icon": "calendar", "label": "09h30", "tier": "fresh"]]],
        ] as [[String: Any]],
        "running": ["Tâches/write.md", "Tâches/read.md"],
        "enCours": [
            ["path": "Tâches/write.md", "importance": 2, "isChronoOpen": true, "workedMinutes": NSNull()],
            ["path": "Tâches/read.md", "importance": 1, "isChronoOpen": true, "workedMinutes": NSNull()],
            ["path": "Tâches/paint.md", "importance": 0, "isChronoOpen": false, "workedMinutes": 65.5],
            ["path": "Tâches/wash.md", "importance": 0, "isChronoOpen": false, "workedMinutes": NSNull()],
        ] as [[String: Any]],
    ]

    /// `day` with `list` replaced.
    static func dayReplacing(_ list: String, with items: [Any]) -> [String: Any] {
        day.merging([list: items]) { $1 }
    }

    /// `_app/tasks-index.json` in schema 2. `day: nil` leaves the section out, as before Helpy published it.
    static func index(today: String = "2026-12-03", tasks: [[String: Any]] = Fixtures.dayTasks, day: [String: Any]? = Fixtures.day,
                      writerVersion: Int = 6) -> String {
        let definitions = try! JSONSerialization.jsonObject(with: Data(definitionsJSON.utf8))
        var index: [String: Any] = [
            "schema": 2, "writerVersion": writerVersion, "generatedAt": "2026-12-03T09:33:06.478Z", "refreshedAt": "2026-12-03T09:33:06.478Z", "today": today,
            "tasks": tasks, "children": [String: Any](), "events": dayEvents,
            "habits": ["definitions": definitions, "progress": [String: Any]()] as [String: Any],
        ]
        if let day { index["day"] = day }
        return String(decoding: try! JSONSerialization.data(withJSONObject: index), as: UTF8.self)
    }

    static let sidecar = index()

    /// Where the stand-in action keeps "today's" note.
    static let todayPath = "Journal/2.md"

    static let jsyamlPath = "_app/shared/external/js-yaml/dist/js-yaml.min.js"

    /// A stand-in for the js-yaml `ObsidianApp` loads from the vault, reading the flat
    /// frontmatter tests write: `key: value` lines and `- item` lists. It refuses any schema but
    /// the core one, throws `YAMLException` as js-yaml does, and records each text it parses in
    /// `parsedYAML`. The real js-yaml runs in `scripts/check-helpy-bridge.mjs`.
    static let jsyaml = #"""
    class YAMLException extends Error {}
    const CORE_SCHEMA = {};
    function scalar(raw) {
      if (raw === "") return null;
      if (/^-?\d+(\.\d+)?$/.test(raw)) return Number(raw);
      if (raw === "true" || raw === "false") return raw === "true";
      if (raw.startsWith('"')) return JSON.parse(raw);
      if (raw.startsWith("'")) return raw.slice(1, -1).replace(/''/g, "'");
      return raw;
    }
    function load(text, options) {
      if (options?.schema !== CORE_SCHEMA) throw new Error("stand-in js-yaml: CORE_SCHEMA expected");
      (globalThis.parsedYAML ??= []).push(text);
      const map = {};
      let key = null;
      for (const line of text.split("\n").filter((line) => line.trim())) {
        const item = /^\s+- (.*)$/.exec(line);
        const pair = /^([\w-]+):\s*(.*)$/.exec(line);
        if (item && key) map[key] = [...(map[key] ?? []), scalar(item[1])];
        else if (pair && !(pair[1] in map)) map[(key = pair[1])] = scalar(pair[2]);
        else throw new YAMLException(`stand-in js-yaml cannot read: ${line}`);
      }
      return map;
    }
    module.exports = { YAMLException, CORE_SCHEMA, load };
    """#

    /// Stand-ins for Helpy's CustomJS at the paths `HabitBridge` loads: the same loader and
    /// container contracts, registry shape and adapter port, with none of Helpy's rules. Those
    /// run against the real Helpy in `scripts/check-helpy-bridge.mjs`.
    static let helpySources: [String: String] = [
        jsyamlPath: jsyaml,
        "_app/CustomJS/src/system/ServiceRegistry.js": "class ServiceRegistry {}",
        "_app/CustomJS/src/system/DependencyContainer.js": #"""
        class DependencyContainer {
          constructor(loader) {
            this.loader = loader;
            this.services = {};
            this.loaded = {};
          }
          async bootstrapFor(names, registryPaths, instances) {
            globalThis.bootstrapped = { names, registryPaths };
            Object.assign(this.services, instances);
            const entries = {};
            for (const path of registryPaths) {
              for (const entry of (await this.loader.load(path, "CONFIG_EXPORTS")).REGISTRY) entries[entry.name] = entry;
            }
            for (const name of names) await this.#load(name, entries);
          }
          async #load(name, entries) {
            if (name in this.services || name in this.loaded) return;
            const entry = entries[name];
            if (!entry) throw new Error(`Component not found: ${name}`);
            const loadDeps = {};
            for (const dep of entry.loadDeps ?? []) {
              await this.#load(dep, entries);
              loadDeps[dep] = this.loaded[dep].Component;
            }
            for (const dep of entry.dependencies) await this.#load(dep, entries);
            this.loaded[name] = { entry, Component: await this.loader.load(entry.path, entry.className, loadDeps) };
          }
          getExposedServiceNames() {
            return Object.keys(this.loaded).filter((name) => this.loaded[name].entry.expose);
          }
          get(name) {
            if (!(name in this.services)) {
              const { entry, Component } = this.loaded[name];
              const dependencies = entry.dependencies.map((dep) => this.get(dep));
              this.services[name] = entry.type === "instance" ? new Component(...dependencies) : Component;
            }
            return this.services[name];
          }
        }
        """#,
        "_app/CustomJS/src/system/ComponentLoader.js": #"""
        class ComponentLoader {
          async load(path, className, loadDeps = {}) {
            const code = (await app.vault.adapter.read(path)).replace(/\/\/ EXPORTS_START[\s\S]*?\/\/ EXPORTS_END/g, "");
            const result = className === "CONFIG_EXPORTS" ? "exports" : className;
            return new Function(...Object.keys(loadDeps), `const exports = {}; ${code}; return ${result};`)(...Object.values(loadDeps));
          }
        }
        // EXPORTS_START
        module.exports = ComponentLoader;
        // EXPORTS_END
        """#,
        "_app/CustomJS/src/system/shared.registry.js": registry([
            #"{ name: "dateArithmetic", path: "Fake/DateArithmetic.js", className: "DateArithmetic", type: "static", dependencies: [], expose: true }"#,
            #"{ name: "clock", path: "Fake/Clock.js", className: "Clock", type: "instance", dependencies: ["dateArithmetic"] }"#,
            #"{ name: "journalConfig", path: "Fake/journal.config.js", className: "CONFIG_EXPORTS", type: "exports", dependencies: [] }"#,
        ]),
        "_app/CustomJS/src/domain/habit/habit.registry.js": habitRegistry(actionDependencies: #"["obsidianHabitAdapter", "habitConfig", "clock"]"#),
        "Fake/DateArithmetic.js": "class DateArithmetic { static day(date) { return date.getDate(); } static nowIso() { return new Date().toISOString(); } }",
        "Fake/Clock.js": "class Clock { constructor(dateArithmetic) {} now() { return new Date(2026, 11, 2, 12); } }",
        "Fake/journal.config.js": #"exports.JOURNAL_BASE = "Journal";"#,
        "Fake/habit.config.js": "exports.JOURNAL_BASE = journalConfig.JOURNAL_BASE;",
        "Fake/HabitIncrementAction.js": #"""
        class HabitIncrementAction {
          constructor(adapter, config, clock) {
            this.adapter = adapter;
            this.today = `${config.JOURNAL_BASE}/${window.customJS.dateArithmetic.day(clock.now())}.md`;
          }
          async getProgress() {
            const progress = {};
            for (const habit of await this.adapter.getHabits()) progress[habit.name] = await this.adapter.readValue(this.today, habit.name);
            return progress;
          }
          async increment(name) {
            if (!this.adapter.getFile(this.today)) throw new Error("Note du jour introuvable");
            await this.adapter.writeValue(this.today, name, (await this.adapter.readValue(this.today, name)) + 1);
          }
        }
        """#,
    ]

    static func registry(_ entries: [String]) -> String {
        "const REGISTRY = [\n\(entries.joined(separator: ",\n"))\n];\nexports.REGISTRY = REGISTRY;"
    }

    static func habitRegistry(actionDependencies: String) -> String {
        registry([
            #"{ name: "habitConfig", path: "Fake/habit.config.js", className: "CONFIG_EXPORTS", type: "exports", dependencies: [], loadDeps: ["journalConfig"] }"#,
            #"{ name: "habitIncrementAction", path: "Fake/HabitIncrementAction.js", className: "HabitIncrementAction", type: "instance", dependencies: \#(actionDependencies) }"#,
        ])
    }

    static func note(habits: [String]) -> String {
        (["---", "type: journal", "habits:"] + habits.map { "  " + $0 } + ["---", "Body"]).joined(separator: "\n")
    }

    /// A throwaway vault on disk with the sidecar, the stand-in Helpy sources and the given files.
    static func vault(_ files: [String: String]) throws -> (HabitVault, URL) {
        let root = try write(helpySources.merging([HabitVault.sidecarPath: sidecar]) { $1 }.merging(files) { $1 })
        return (HabitVault(root: root), root)
    }

    /// The registries `TaskBridge` hands Helpy's container, in its order, read from its source.
    static let taskRegistryPaths = TaskBridge.source.components(separatedBy: "\"").filter { $0.hasSuffix(".registry.js") }

    /// `TaskBridge`'s registry named `<name>.registry.js`.
    static func taskRegistryPath(_ name: String) -> String {
        taskRegistryPaths.first(where: { $0.hasSuffix("/\(name).registry.js") })!
    }

    static let sidecarRegistryPath = taskRegistryPath("sidecar")

    /// Stand-ins for the task side of Helpy's CustomJS at the paths `TaskBridge` loads: Helpy's
    /// names over the `app` they reach, with none of Helpy's rules. Its action writes the note's
    /// frontmatter through Obsidian's `processFrontMatter`, and its refresh publishes
    /// `Fake/next-index.json` as the index.
    static let taskSources: [String: String] = [
        taskRegistryPath("task"): registry([
            #"{ name: "obsidianAdapter", path: "Fake/ObsidianAdapter.js", className: "ObsidianAdapter", type: "instance", dependencies: [] }"#,
            #"{ name: "taskChronoActions", path: "Fake/TaskChronoActions.js", className: "TaskChronoActions", type: "instance", dependencies: ["obsidianAdapter"], expose: true }"#,
        ]),
        sidecarRegistryPath: sidecarRegistry(className: "SidecarIndex"),
        taskRegistryPath("calendar"): registry([]),
        taskRegistryPath("agenda"): registry([]),
        "Fake/ObsidianAdapter.js": "class ObsidianAdapter { initialize(app) { this.app = app; } }",
        "Fake/TaskChronoActions.js": #"""
        class TaskChronoActions {
          constructor(adapter) {
            this.adapter = adapter;
          }
          async start(path, startedAt) {
            await this.#set(path, { status: "doing", started: startedAt, chrono: crypto.randomUUID() });
          }
          async stop(path) {
            await this.#set(path, { status: "todo" });
          }
          async complete(path, completedAt) {
            await this.#set(path, { status: "done", completedDate: completedAt });
          }
          async #set(path, fields) {
            const file = this.adapter.app.vault.getAbstractFileByPath(path);
            if (!file) throw new Error(`Tâche introuvable : ${path}`);
            console.info(`stand-in: ${path}`);
            await this.adapter.app.fileManager.processFrontMatter(file, (frontmatter) => Object.assign(frontmatter, fields));
          }
        }
        """#,
        "Fake/SidecarIndex.js": #"""
        class SidecarIndex {
          constructor(adapter) {
            this.adapter = adapter;
          }
          async refresh() {
            const text = await this.adapter.app.vault.adapter.read("Fake/next-index.json");
            await this.adapter.app.vault.adapter.write("_app/tasks-index.json", text);
            return JSON.parse(text);
          }
        }
        """#,
        "Fake/DesktopSidecarIndex.js": "class DesktopSidecarIndex { async refresh() { return null; } }",
    ]

    static func sidecarRegistry(className: String) -> String {
        registry([#"{ name: "sidecarIndex", path: "Fake/\#(className).js", className: "\#(className)", type: "instance", dependencies: ["obsidianAdapter", "dateArithmetic"] }"#])
    }

    /// A throwaway vault holding only the given index.
    static func taskVault(_ index: String) throws -> TaskVault {
        TaskVault(root: try write([HabitVault.sidecarPath: index]), cacheFolder: try cacheFolder())
    }

    /// A throwaway vault for `TaskBridge`: the stand-in Helpy sources, the index of 2026-12-03,
    /// the one the stand-in refresh publishes next (2026-12-04), and the given files.
    static func taskBridgeVault(_ files: [String: String]) throws -> (TaskVault, URL) {
        let indexes = [HabitVault.sidecarPath: index(), "Fake/next-index.json": index(today: "2026-12-04")]
        let root = try write(helpySources.merging(taskSources) { $1 }.merging(indexes) { $1 }.merging(files) { $1 })
        return (TaskVault(root: root, cacheFolder: try cacheFolder()), root)
    }

    /// An empty folder outside any vault, as the app group is.
    static func cacheFolder() throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    /// A throwaway vault holding `files`.
    static func write(_ files: [String: String]) throws -> URL {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        for (path, text) in files {
            let url = root.appendingPathComponent(path)
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try text.write(to: url, atomically: true, encoding: .utf8)
        }
        return root
    }
}
