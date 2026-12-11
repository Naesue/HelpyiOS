import Foundation
import JavaScriptCore

/// One of Helpy's bridges (`HabitBridge`, `TaskBridge`, `TaskFieldBridge`) booted in a `JSContext`: the
/// bridge's async boot function runs once, and what it resolves to answers every call.
struct HelpyRuntime {
    let context: JSContext
    /// What the bridge's boot resolved to.
    let root: JSValue

    init(bridge: String, arguments: [Any], in context: JSContext) throws {
        let boot = context.evaluateScript(bridge)
        root = try Self.settle(boot?.call(withArguments: arguments), in: context)
        self.context = context
    }

    /// Calls `method` on what the bridge returned and waits for its promise.
    func call(_ method: String, _ arguments: [Any] = []) throws -> JSValue {
        try Self.settle(root.invokeMethod(method, withArguments: arguments), in: context)
    }

    /// Helpy's actions are async. JavaScriptCore runs pending promise jobs before a call
    /// from Swift returns, and every vault access here is synchronous, so the promise has
    /// settled by the time `then` returns; one still pending fails loud.
    static func settle(_ promise: JSValue?, in context: JSContext) throws -> JSValue {
        try rethrowException(in: context)
        var outcome: Result<JSValue, HelpyError>?
        let fulfil: @convention(block) (JSValue) -> Void = { outcome = .success($0) }
        let reject: @convention(block) (JSValue) -> Void = { outcome = .failure(.helpyCodeFailed(Self.message(of: $0))) }
        promise?.invokeMethod("then", withArguments: [fulfil, reject])
        try rethrowException(in: context)
        guard let outcome else { throw HelpyError.helpyCodePending }
        return try outcome.get()
    }

    /// A script error leaves `context.exception` set rather than throwing.
    static func rethrowException(in context: JSContext) throws {
        guard let exception = context.exception else { return }
        context.exception = nil
        throw HelpyError.helpyCodeFailed(message(of: exception))
    }

    /// An Error's `message`, or the thrown value itself.
    static func message(of thrown: JSValue) -> String {
        guard thrown.isObject, let message = thrown.forProperty("message"), !message.isUndefined else { return thrown.toString() }
        return message.toString()
    }
}

/// Helpy's own `HabitIncrementAction`, booted from the vault's bundle by `HabitBridge`,
/// so the iPhone never keeps a copy of Helpy's habit rules.
extension HelpyRuntime {
    init(host: HabitHost) throws {
        let context: JSContext = JSContext()
        try self.init(bridge: HabitBridge.source, arguments: [host.object(in: context)], in: context)
    }

    /// `getProgress()`: each habit's count, today for daily habits, this week for weekly ones. A
    /// count need not be whole: Anki's half-done day is 0.5.
    func progress() throws -> [String: Double] {
        let counts = try call("getProgress")
        guard let numbers = counts.toDictionary() as? [String: Double] else {
            throw HelpyError.helpyCodeFailed("getProgress : \(counts) n’est pas une table de nombres")
        }
        return numbers
    }

    /// `increment(name)`: Helpy computes the next value and writes it into today's note.
    func increment(_ name: String) throws {
        _ = try call("increment", [name])
    }

    /// `isAutomatic(name)`: whether Helpy fills the habit itself (Anki's), so no tap counts it.
    func isAutomatic(_ name: String) throws -> Bool {
        let answer = try call("isAutomatic", [name])
        guard answer.isBoolean else {
            throw HelpyError.helpyCodeFailed("isAutomatic : \(answer) n’est pas un booléen")
        }
        return answer.toBool()
    }
}
