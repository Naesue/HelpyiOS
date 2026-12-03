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

    static let sidecar = #"{"schema": 2, "generatedAt": "2026-12-02T22:26:08.712Z", "habits": {"definitions": \#(definitionsJSON), "progress": {}}}"#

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
        "Fake/DateArithmetic.js": "class DateArithmetic { static day(date) { return date.getDate(); } }",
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
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let all = helpySources.merging([HabitVault.sidecarPath: sidecar]) { $1 }.merging(files) { $1 }
        for (path, text) in all {
            let url = root.appendingPathComponent(path)
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try text.write(to: url, atomically: true, encoding: .utf8)
        }
        return (HabitVault(root: root), root)
    }
}
