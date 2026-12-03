import Foundation
import JavaScriptCore
import os

/// The script that boots Helpy's own `taskChronoActions` and `sidecarIndex` from the vault's
/// sources, over the iPhone's side of Obsidian (`ObsidianApp`).
///
/// Helpy's `ComponentLoader` evaluates each file, and Helpy's `DependencyContainer` reads the
/// shared, task, sidecar, calendar, habit and agenda registries and builds what the two services
/// need (`bootstrapFor`). The script knows the system file paths, those registries and the names
/// it asks for, never how Helpy builds a service, and never a rule: start, stop, done, the time
/// entries and the index are Helpy's. `scripts/check-helpy-bridge.mjs` runs it against a Helpy
/// checkout.
struct TaskBridge {
    static let source = #"""
    // BRIDGE_START
    (async function bootTaskActions(obsidian, platform) {
      const SYSTEM = "_app/CustomJS/src/system";
      const REGISTRY_PATHS = [
        `${SYSTEM}/shared.registry.js`,
        "_app/CustomJS/src/domain/task/task.registry.js",
        "_app/CustomJS/src/services/actions/sidecar/sidecar.registry.js",
        "_app/CustomJS/src/domain/calendar/calendar.registry.js",
        "_app/CustomJS/src/domain/habit/habit.registry.js",
        "_app/CustomJS/src/domain/agenda/agenda.registry.js",
      ];
      // TaskRules, TaskDateRules and Formatting reach these through window.customJS without a
      // registry dependency, so bootstrapFor would not build them for the two services.
      const REACHED_UNDECLARED = ["taskSort", "taskFilter", "taskGraphRulesClass", "dateParser", "formatConfig", "nameResolver", "phoneFormatter"];

      // What Obsidian's own runtime gives Helpy's code: a log, a console and random UUIDs.
      const text = (part) => (part instanceof Error ? part.message : String(part));
      const logger = (name) => Object.fromEntries(["debug", "info", "warn", "error"].map((level) =>
        [level, (...parts) => platform.log(level, name, parts.map(text).join(" "))]));
      const consoleLog = logger("console");
      globalThis.console = { ...consoleLog, log: consoleLog.info };
      globalThis.crypto = { randomUUID: () => platform.randomUUID() };
      globalThis.window = globalThis;
      window.customJS = {};
      globalThis.app = obsidian.app;
      globalThis.require = obsidian.require;

      // Same evaluation as Helpy's BootContainer.
      const loaderSource = await app.vault.adapter.read(`${SYSTEM}/ComponentLoader.js`);
      const cleaned = loaderSource.replace(/\/\/ EXPORTS_START[\s\S]*?\/\/ EXPORTS_END/g, "");
      const loader = new (new Function(`${cleaned}; return ComponentLoader;`)())();
      const ServiceRegistry = await loader.load(`${SYSTEM}/ServiceRegistry.js`, "ServiceRegistry");
      const DependencyContainer = await loader.load(`${SYSTEM}/DependencyContainer.js`, "DependencyContainer");
      const container = new DependencyContainer(loader, { createLogger: logger }, new ServiceRegistry());
      await container.bootstrapFor(["taskChronoActions", "sidecarIndex", ...REACHED_UNDECLARED], REGISTRY_PATHS, {});
      // As Helpy's BootContainer, then Index: the adapter gets `app`, and every exposed
      // service is built on its first use.
      container.get("obsidianAdapter").initialize(app);
      for (const name of container.getExposedServiceNames()) {
        Object.defineProperty(window.customJS, name, { get: () => container.get(name), configurable: true });
      }

      const actions = container.get("taskChronoActions");
      const sidecarIndex = container.get("sidecarIndex");
      const now = () => container.get("dateArithmetic").nowIso();
      return {
        start: async (path) => actions.start(path, now()),
        stop: async (path) => actions.stop(path),
        complete: async (path) => actions.complete(path, now()),
        refresh: async () => sidecarIndex.refresh(),
      };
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

    /// Helpy runs the verb on the note, then rewrites `_app/tasks-index.json`; the parses this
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
