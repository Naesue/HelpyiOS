import Foundation
import JavaScriptCore

/// The script that boots Helpy's own `TaskFieldRules` from the vault's
/// `_app/helpy-ios-bridge.js`, so a tile asks Helpy what a task's fields mean (a note without
/// `importance` tints as Helpy's task rows do) instead of deciding it here. Like `HabitBridge`,
/// it knows the bundle's path and the function's name, never a rule.
/// `scripts/check-helpy-bridge.mjs` runs it against a Helpy checkout.
enum TaskFieldBridge {
    static let source = #"""
    // BRIDGE_START
    (async function bootTaskFieldRules(host) {
      // As a script, so the bundle's `var HelpyIOSBridge` is a global.
      (0, eval)(host.read("_app/helpy-ios-bridge.js"));
      return HelpyIOSBridge.createTaskFieldBridge();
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
