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
    /// identity fields and `_*` fields, of which the tiles read only a few.
    static let dayTasks: [[String: Any]] = [
        ["path": "Tâches/write.md", "basename": "write", "name": "Écrire", "importance": 3, "status": "doing",
         "_priority": 7, "_sessionCount": 2, "_closedTotalMs": 1_200_000, "_openStart": "2026-12-03T09:29:34.000Z"],
        ["path": "Tâches/read.md", "basename": "read", "name": "Lire", "importance": 1, "status": "doing",
         "_sessionCount": 1, "_closedTotalMs": 0, "_openStart": "2026-12-03T10:00:46+01:00"],
        ["path": "Tâches/call.md", "basename": "call", "name": "Appeler", "importance": 2, "status": "todo", "scheduled": "2026-12-03"],
        ["path": "Tâches/file.md", "basename": "file", "name": "Classer", "status": "todo", "due": "2026-12-03"],
        ["path": "Tâches/late.md", "basename": "late", "name": "Rendre", "importance": 4, "status": "todo", "due": "2026-12-01"],
        ["path": "Tâches/span-far.md", "basename": "span-far", "name": "Ranger", "importance": 2, "status": "todo",
         "scheduled": "2026-12-01", "due": "2026-12-09"],
        ["path": "Tâches/span-near.md", "basename": "span-near", "name": "Trier", "importance": 1, "status": "todo",
         "scheduled": "2026-12-02", "due": "2026-12-05"],
    ]

    static let dayEvents: [[String: Any]] = [
        ["path": "Calendrier/dentiste.md", "basename": "dentiste", "name": "Dentiste", "start": "2026-12-03", "_calendarColor": "#039be5"],
    ]

    /// Lists in an order no Swift sort would give, so a test can tell Helpy's order is kept.
    static let day: [String: Any] = [
        "timeline": [
            ["path": "Calendrier/dentiste.md", "kind": "event", "start": 540, "end": 600, "col": 0, "n": 2],
            ["path": "Tâches/call.md", "kind": "task", "start": 570, "end": 600, "col": 1, "n": 2],
        ] as [[String: Any]],
        "noHour": [["path": "Tâches/file.md", "kind": "due"], ["path": "Tâches/write.md", "kind": "task"]],
        "late": [["path": "Tâches/late.md", "daysLate": 2]] as [[String: Any]],
        "next": [
            ["path": "Tâches/file.md", "start": NSNull(), "daysLate": NSNull()],
            ["path": "Tâches/late.md", "start": NSNull(), "daysLate": 2],
            ["path": "Tâches/call.md", "start": 570, "daysLate": NSNull()],
        ] as [[String: Any]],
        "running": ["Tâches/write.md", "Tâches/read.md"],
        "continue": [
            ["path": "Tâches/span-near.md", "importance": 1, "due": "2026-12-05", "duringLabel": "2 jours", "duringTier": "fresh"],
            ["path": "Tâches/span-far.md", "importance": 2, "due": "2026-12-09", "duringLabel": "6 jours", "duringTier": "cool"],
        ] as [[String: Any]],
    ]

    /// `_app/.sidecar/tasks-index.json` in schema 2. `day: nil` leaves the section out, as before Helpy published it.
    static func index(today: String = "2026-12-03", tasks: [[String: Any]] = Fixtures.dayTasks, day: [String: Any]? = Fixtures.day) -> String {
        let definitions = try! JSONSerialization.jsonObject(with: Data(definitionsJSON.utf8))
        var index: [String: Any] = [
            "schema": 2, "generatedAt": "2026-12-03T09:33:06.478Z", "refreshedAt": "2026-12-03T09:33:06.478Z", "today": today,
            "tasks": tasks, "children": [String: Any](), "events": dayEvents,
            "habits": ["definitions": definitions, "progress": [String: Any]()] as [String: Any],
        ]
        if let day { index["day"] = day }
        return String(decoding: try! JSONSerialization.data(withJSONObject: index), as: UTF8.self)
    }

    static let sidecar = index()

    /// Where the stand-in habit bridge keeps "today's" note.
    static let todayPath = "Journal/2.md"

    static let bridgePath = "_app/helpy-ios-bridge.js"

    /// A stand-in for the bundle Helpy builds for JavaScriptCore: the same global
    /// `HelpyIOSBridge`, its bridges over the same ports, and a `yaml`, with none of Helpy's
    /// rules. Those run against the real bundle in `scripts/check-helpy-bridge.mjs`.
    ///
    /// - `yaml` reads the flat frontmatter tests write (`key: value` lines and `- item` lists),
    ///   refuses any schema but the core one, throws `YAMLException` as js-yaml does, and records
    ///   each text it parses in `parsedYAML`.
    /// - `createHabitBridge` counts and bumps habits in `Journal/2.md`, and calls a habit marked
    ///   `auto` automatic.
    /// - `createTaskBridge` writes a note's frontmatter through Obsidian's `processFrontMatter`,
    ///   and its refresh publishes `Fake/next-index.json` as the index, or nothing when the vault
    ///   has none, as Helpy does off the iPhone.
    /// - `createTaskFieldBridge` answers -7 for a missing importance, a value no Swift default
    ///   would give.
    /// - `createReminderBridge`'s diff appends what it was given to `Fake/reminders-seen.json` and
    ///   answers the next diff of `Fake/reminder-diffs.json`, one per boot. With
    ///   `Fake/reminder-diffs-by-list.json` it answers instead the diff keyed by the listed ids,
    ///   joined by commas, so syncs that overlap each answer what they read.
    static let bridge = #"""
    var HelpyIOSBridge = (() => {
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

      function createHabitBridge(host) {
        const today = "Journal/2.md";
        const valueOf = (name) => Number(new RegExp(`^  ${name}: (\\S+)$`, "m").exec(host.read(today))?.[1] ?? 0);
        return {
          async getProgress() {
            const progress = {};
            for (const habit of JSON.parse(host.sidecar).habits.definitions) progress[habit.name] = valueOf(habit.name);
            return progress;
          },
          async increment(name) {
            if (!host.exists(today)) throw new Error("Note du jour introuvable");
            host.writeHabit(today, name, valueOf(name) + 1);
          },
          async isAutomatic(name) {
            const habit = JSON.parse(host.sidecar).habits.definitions.find((definition) => definition.name === name);
            if (!habit) throw new Error(`Habitude inconnue: ${name}`);
            return habit.auto === true;
          },
        };
      }

      function createTaskBridge(obsidian, platform) {
        if (!obsidian?.app || typeof platform?.log !== "function") throw new Error("stand-in: no shim or platform");
        const { app } = obsidian;
        async function set(path, fields) {
          const file = app.vault.getAbstractFileByPath(path);
          if (!file) throw new Error(`Tâche introuvable : ${path}`);
          console.info(`stand-in: ${path}`);
          await app.fileManager.processFrontMatter(file, (frontmatter) => Object.assign(frontmatter, fields));
        }
        return {
          start: async (path) => set(path, { status: "doing", started: new Date().toISOString(), chrono: crypto.randomUUID() }),
          stop: async (path) => set(path, { status: "todo" }),
          complete: async (path) => set(path, { status: "done", completedDate: new Date().toISOString() }),
          refresh: async () => {
            if (!(await app.vault.adapter.exists("Fake/next-index.json"))) return null;
            const text = await app.vault.adapter.read("Fake/next-index.json");
            await app.vault.adapter.write("_app/.sidecar/tasks-index.json", text);
            return JSON.parse(text);
          },
        };
      }

      function createTaskFieldBridge() {
        return { importance: async (meta) => JSON.parse(meta).importance ?? -7 };
      }

      function createReminderBridge(obsidian, platform) {
        if (!obsidian?.app || typeof platform?.log !== "function") throw new Error("stand-in: no shim or platform");
        const { adapter } = obsidian.app.vault;
        return {
          diff: async (reminders, writer, seenUuids = []) => {
            const byListPath = "Fake/reminder-diffs-by-list.json";
            if (await adapter.exists(byListPath)) {
              const listKey = reminders.map(({ id }) => id).join(",");
              const answer = JSON.parse(await adapter.read(byListPath))[listKey];
              if (!answer) throw new Error(`stand-in: no diff for the list ${listKey}`);
              return answer;
            }
            const seenPath = "Fake/reminders-seen.json";
            const seen = (await adapter.exists(seenPath)) ? JSON.parse(await adapter.read(seenPath)) : [];
            await adapter.write(seenPath, JSON.stringify([...seen, { reminders, writer, seenUuids }]));
            return JSON.parse(await adapter.read("Fake/reminder-diffs.json"))[seen.length];
          },
        };
      }

      return {
        yaml: { YAMLException, CORE_SCHEMA, load },
        createHabitBridge,
        createTaskBridge,
        createTaskFieldBridge,
        createReminderBridge,
      };
    })();
    """#

    static func note(habits: [String]) -> String {
        (["---", "type: journal", "habits:"] + habits.map { "  " + $0 } + ["---", "Body"]).joined(separator: "\n")
    }

    /// A throwaway vault on disk with the sidecar, the stand-in bundle and the given files.
    static func vault(_ files: [String: String]) throws -> (HabitVault, URL) {
        let root = try write([bridgePath: bridge, HabitVault.sidecarPath: sidecar].merging(files) { $1 })
        return (HabitVault(root: root), root)
    }

    /// A throwaway vault holding only the given index.
    static func taskVault(_ index: String) throws -> TaskVault {
        TaskVault(root: try write([HabitVault.sidecarPath: index]), cacheFolder: try cacheFolder())
    }

    /// A throwaway vault for `TaskBridge`: the stand-in bundle, the index of 2026-12-03, the one
    /// the stand-in refresh publishes next (2026-12-04) unless `nextIndex` is nil, and the given files.
    static func taskBridgeVault(_ files: [String: String], nextIndex: String? = Fixtures.index(today: "2026-12-04")) throws -> (TaskVault, URL) {
        var indexes = [HabitVault.sidecarPath: index()]
        indexes["Fake/next-index.json"] = nextIndex
        let root = try write([bridgePath: bridge].merging(indexes) { $1 }.merging(files) { $1 })
        return (TaskVault(root: root, cacheFolder: try cacheFolder()), root)
    }

    /// A throwaway vault for `ReminderSync`: `taskBridgeVault`, plus the diffs the stand-in
    /// reminder bridge answers, one per pass.
    static func reminderVault(diffs: [[String: Any]], _ files: [String: String]) throws -> (TaskVault, URL) {
        let answers = String(decoding: try JSONSerialization.data(withJSONObject: diffs), as: UTF8.self)
        return try taskBridgeVault(files.merging(["Fake/reminder-diffs.json": answers]) { $1 })
    }

    /// `reminderVault`, the stand-in answering by the list each pass read rather than by pass.
    static func reminderVault(diffsByList: [String: [String: Any]], _ files: [String: String]) throws -> (TaskVault, URL) {
        let answers = String(decoding: try JSONSerialization.data(withJSONObject: diffsByList), as: UTF8.self)
        return try taskBridgeVault(files.merging(["Fake/reminder-diffs-by-list.json": answers]) { $1 })
    }

    /// A throwaway vault for `TaskFieldBridge`.
    static func fieldVault() throws -> (TaskVault, URL) {
        let root = try write([bridgePath: bridge])
        return (TaskVault(root: root, cacheFolder: try cacheFolder()), root)
    }

    /// An empty folder outside any vault, as the app group is.
    static func cacheFolder() throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    private static func write(_ files: [String: String]) throws -> URL {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        for (path, text) in files {
            let url = root.appendingPathComponent(path)
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try text.write(to: url, atomically: true, encoding: .utf8)
        }
        return root
    }
}
