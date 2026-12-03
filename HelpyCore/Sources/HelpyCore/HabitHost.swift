import Foundation
import JavaScriptCore

/// What the iPhone hands Helpy's code: the vault's files for Helpy's loader, and the
/// `habits:` map of daily notes for Helpy's habit adapter port (`HabitBridge`). It reads
/// and writes what it is told to; every decision stays in Helpy.
struct HabitHost {
    let files: VaultFiles
    let sidecarText: String

    /// The `host` object `HabitBridge` receives.
    func object(in context: JSContext) -> JSValue {
        let host = JSValue(newObjectIn: context)!
        host.setValue(sidecarText, forProperty: "sidecar")
        host.setValue(read, forProperty: "read")
        host.setValue(exists, forProperty: "exists")
        host.setValue(habitValues, forProperty: "habitValues")
        host.setValue(writeHabit, forProperty: "writeHabit")
        return host
    }

    var read: @convention(block) (String) -> String? {
        { path in Self.surfacing { try files.read(path) } }
    }

    var exists: @convention(block) (String) -> Bool {
        { path in files.exists(path) }
    }

    var habitValues: @convention(block) (String) -> NSDictionary? {
        { path in Self.surfacing { try DailyNote(text: files.read(path), path: path).habitValues() as NSDictionary } }
    }

    var writeHabit: @convention(block) (String, String, JSValue) -> Void {
        { path, name, value in _ = Self.surfacing { try write(value, of: name, into: path) } }
    }

    /// Only whole numbers are written, so a future Helpy value of another shape fails loud.
    func write(_ value: JSValue, of name: String, into path: String) throws {
        guard value.isNumber, let count = Int(exactly: value.toDouble()) else {
            throw HelpyError.habitValueNotInteger(name: name, value: "\(value)")
        }
        try files.update(path) { text in
            var note = DailyNote(text: text, path: path)
            try note.setCount(count, of: name)
            return note.text
        }
    }

    /// A Swift failure becomes an exception in the JavaScript that called in, where
    /// Helpy's code sees it like any adapter error.
    static func surfacing<T>(_ body: () throws -> T) -> T? {
        do {
            return try body()
        } catch {
            let context = JSContext.current()!
            context.exception = JSValue(newErrorFromMessage: HelpyError.describe(error), in: context)
            return nil
        }
    }
}
