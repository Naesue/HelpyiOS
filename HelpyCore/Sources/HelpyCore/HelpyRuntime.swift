import Foundation
import JavaScriptCore

/// Helpy's own `HabitIncrementAction`, booted from the vault's sources by `HabitBridge`,
/// so the iPhone never keeps a copy of Helpy's habit rules.
struct HelpyRuntime {
    let context: JSContext
    let action: JSValue

    init(host: HabitHost) throws {
        let context: JSContext = JSContext()
        let boot = context.evaluateScript(HabitBridge.source)
        action = try Self.settle(boot?.call(withArguments: [host.object(in: context)]), in: context)
        self.context = context
    }

    /// `getProgress()`: each habit's count, today for daily habits, this week for weekly ones.
    func progress() throws -> [String: Int] {
        let counts = try Self.settle(action.invokeMethod("getProgress", withArguments: []), in: context)
        guard let numbers = counts.toDictionary() as? [String: Int] else {
            throw HelpyError.helpyCodeFailed("getProgress : \(counts) n’est pas une table de nombres entiers")
        }
        return numbers
    }

    /// `increment(name)`: Helpy computes the next value and writes it into today's note.
    func increment(_ name: String) throws {
        _ = try Self.settle(action.invokeMethod("increment", withArguments: [name]), in: context)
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
