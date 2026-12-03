import Foundation
import JavaScriptCore

/// The script that boots Helpy's own `TaskFieldRules` from the vault's sources, so a tile asks
/// Helpy what a task's fields mean (a note without `importance` tints as Helpy's task rows do)
/// instead of deciding it here. Like `HabitBridge`, it knows the system file paths, the shared
/// and task registries and the name it asks for, never a rule. `scripts/check-helpy-bridge.mjs`
/// runs it against a Helpy checkout.
enum TaskFieldBridge {
    static let source = #"""
    // BRIDGE_START
    (async function bootTaskFieldRules(host) {
      const SYSTEM = "_app/CustomJS/src/system";
      const REGISTRY_PATHS = [`${SYSTEM}/shared.registry.js`, "_app/CustomJS/src/domain/task/task.registry.js"];

      // Same evaluation as Helpy's BootContainer.
      function bootLoader(source) {
        const cleaned = source.replace(/\/\/ EXPORTS_START[\s\S]*?\/\/ EXPORTS_END/g, "");
        const ComponentLoader = new Function(`${cleaned}; return ComponentLoader;`)();
        return new ComponentLoader();
      }

      globalThis.window = globalThis;
      window.customJS = {};
      globalThis.app = { vault: { adapter: { read: (path) => host.read(path) } } };
      const loader = bootLoader(host.read(`${SYSTEM}/ComponentLoader.js`));
      const ServiceRegistry = await loader.load(`${SYSTEM}/ServiceRegistry.js`, "ServiceRegistry");
      const DependencyContainer = await loader.load(`${SYSTEM}/DependencyContainer.js`, "DependencyContainer");
      const container = new DependencyContainer(loader, null, new ServiceRegistry());
      await container.bootstrapFor(["taskFieldRulesClass"], REGISTRY_PATHS, {});
      const rules = container.get("taskFieldRulesClass");
      // A task meta crosses as JSON, so a missing field stays missing.
      return { importance: async (meta) => rules.importance(JSON.parse(meta)) };
    })
    // BRIDGE_END
    """#
}

/// What Helpy's `TaskFieldRules` says a task's fields mean, from one boot of Helpy's code.
public struct TaskFields {
    let runtime: HelpyRuntime

    init(files: VaultFiles) throws {
        let context: JSContext = JSContext()
        let host = JSValue(newObjectIn: context)!
        let read: @convention(block) (String) -> String? = { path in HabitHost.surfacing { try files.read(path) } }
        host.setValue(read, forProperty: "read")
        runtime = try HelpyRuntime(bridge: TaskFieldBridge.source, arguments: [host], in: context)
    }

    /// `TaskFieldRules.importance`: the level Helpy's task rows tint the task with.
    public func importance(of task: DayTask) throws -> Int {
        let meta = String(decoding: try JSONEncoder().encode(Meta(importance: task.importance)), as: UTF8.self)
        let level = try runtime.call("importance", [meta])
        guard level.isNumber, let whole = Int(exactly: level.toDouble()) else {
            throw HelpyError.helpyCodeFailed("TaskFieldRules.importance : \(level) n’est pas un nombre entier")
        }
        return whole
    }

    /// The fields of a task meta the rules read, as the index row holds them.
    private struct Meta: Encodable {
        let importance: Int?
    }
}

extension TaskVault {
    public func fields() throws -> TaskFields {
        try TaskFields(files: files)
    }
}
