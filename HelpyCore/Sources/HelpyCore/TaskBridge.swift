import Foundation
import JavaScriptCore
import os

/// The script that boots Helpy's own start, stop, done and index refresh from the vault's
/// `_app/helpy-ios-bridge.js`, the bundle Helpy builds for JavaScriptCore, over the iPhone's
/// side of Obsidian (`ObsidianApp`).
///
/// It gives Helpy's code what Obsidian's runtime would (a console and random UUIDs), evaluates
/// the bundle and asks it for the bridge it names: `HelpyIOSBridge.createTaskBridge` for the
/// four calls of a tap, which Helpy wires with the tap's own subgraph
/// (`src/ios-bridge/TaskTapGraph.js`), or `createReminderBridge` (`ReminderBridge`). The script
/// knows the bundle's path and the function's name, never how Helpy builds a service, and never
/// a rule: start, stop, done, the time entries and the index are Helpy's.
/// `scripts/check-helpy-bridge.mjs` runs it against a Helpy checkout.
struct TaskBridge {
    static let source = #"""
    // BRIDGE_START
    (async function bootObsidianBridge(obsidian, platform, bridgeName) {
      const text = (part) => (part instanceof Error ? part.message : String(part));
      const consoleLog = Object.fromEntries(["debug", "info", "warn", "error"].map((level) =>
        [level, (...parts) => platform.log(level, "console", parts.map(text).join(" "))]));
      globalThis.console = { ...consoleLog, log: consoleLog.info };
      globalThis.crypto = { randomUUID: () => platform.randomUUID() };

      // As a script, so the bundle's `var HelpyIOSBridge` is a global: ObsidianApp parses
      // frontmatter with its `yaml`.
      (0, eval)(await obsidian.app.vault.adapter.read("_app/helpy-ios-bridge.js"));
      // A bundle Sync has not brought up to date yet lacks the newest bridge.
      if (typeof HelpyIOSBridge[bridgeName] !== "function") {
        throw new Error(`_app/helpy-ios-bridge.js n’a pas ${bridgeName} : ouvre Obsidian sur l’iPhone pour recevoir le Helpy à jour.`);
      }
      return HelpyIOSBridge[bridgeName](obsidian, platform);
    })
    // BRIDGE_END
    """#

    /// What a tap asks of Helpy, by the name of the bridge's function.
    enum Verb: String {
        case start, stop, complete
    }

    let obsidian: ObsidianApp
    let runtime: HelpyRuntime

    /// One boot per tap: nothing Helpy builds outlives it.
    init(files: VaultFiles, cache: FrontmatterCache) throws {
        let booted = try Self.boot("createTaskBridge", files: files, cache: cache)
        obsidian = booted.obsidian
        runtime = booted.runtime
    }

    /// The bridge `bridgeName` of Helpy's bundle, booted over the vault in a context of its own.
    static func boot(_ bridgeName: String, files: VaultFiles, cache: FrontmatterCache) throws -> (obsidian: ObsidianApp, runtime: HelpyRuntime) {
        let context: JSContext = JSContext()
        let obsidian = try ObsidianApp(files: files, cache: cache, in: context)
        let runtime = try HelpyRuntime(bridge: source, arguments: [obsidian.shim, platform(in: context), bridgeName], in: context)
        return (obsidian, runtime)
    }

    /// Helpy runs the verb on the note, then rewrites its index.
    func run(_ verb: Verb, on path: String) throws {
        _ = try runtime.call(verb.rawValue, [path])
        try refresh()
    }

    /// Helpy rewrites `_app/.sidecar/tasks-index.json` for the current day; the parses this boot
    /// made are kept for the next one.
    func refresh() throws {
        guard try !runtime.call("refresh").isNull else { throw HelpyError.indexNotRewritten }
        try obsidian.rememberFrontmatter()
    }

    /// The `platform` object the script receives.
    static func platform(in context: JSContext) -> JSValue {
        let platform = JSValue(newObjectIn: context)!
        platform.setValue(randomUUID, forProperty: "randomUUID")
        platform.setValue(log, forProperty: "log")
        return platform
    }

    static var randomUUID: @convention(block) () -> String {
        { UUID().uuidString.lowercased() }
    }

    static let logTypes: [String: OSLogType] = ["error": .error, "warn": .default, "info": .info, "debug": .debug]

    /// Helpy's log lines go to the unified log, where Console.app shows them.
    static var log: @convention(block) (String, String, String) -> Void {
        { level, name, text in
            Logger(subsystem: "HelpyCore", category: "Helpy").log(level: TaskBridge.logTypes[level]!, "\(name, privacy: .public): \(text, privacy: .public)")
        }
    }
}
