import Foundation
import JavaScriptCore
import os

/// The script that boots Helpy's own start, stop, done and index refresh from the vault's
/// `_app/helpy-ios-bridge.js`, the bundle Helpy builds for JavaScriptCore, over the iPhone's
/// side of Obsidian (`ObsidianApp`).
///
/// It gives Helpy's code what Obsidian's runtime would (a console and random UUIDs), evaluates
/// the bundle and asks `HelpyIOSBridge.createTaskBridge` for the four calls. Helpy wires them
/// with the tap's own subgraph (`src/ios-bridge/TaskTapGraph.js`). The script knows the bundle's path and the
/// function's name, never how Helpy builds a service, and never a rule: start, stop, done, the
/// time entries and the index are Helpy's. `scripts/check-helpy-bridge.mjs` runs it against a
/// Helpy checkout.
struct TaskBridge {
    static let source = #"""
    // BRIDGE_START
    (async function bootTaskActions(obsidian, platform) {
      const text = (part) => (part instanceof Error ? part.message : String(part));
      const consoleLog = Object.fromEntries(["debug", "info", "warn", "error"].map((level) =>
        [level, (...parts) => platform.log(level, "console", parts.map(text).join(" "))]));
      globalThis.console = { ...consoleLog, log: consoleLog.info };
      globalThis.crypto = { randomUUID: () => platform.randomUUID() };

      // As a script, so the bundle's `var HelpyIOSBridge` is a global: ObsidianApp parses
      // frontmatter with its `yaml`.
      (0, eval)(await obsidian.app.vault.adapter.read("_app/helpy-ios-bridge.js"));
      return HelpyIOSBridge.createTaskBridge(obsidian, platform);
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
        let context: JSContext = JSContext()
        let obsidian = try ObsidianApp(files: files, cache: cache, in: context)
        runtime = try HelpyRuntime(bridge: Self.source, arguments: [obsidian.shim, Self.platform(in: context)], in: context)
        self.obsidian = obsidian
    }

    /// Helpy runs the verb on the note, then rewrites `_app/.sidecar/tasks-index.json`; the parses this
    /// boot made are kept for the next one.
    func run(_ verb: Verb, on path: String) throws {
        _ = try runtime.call(verb.rawValue, [path])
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
