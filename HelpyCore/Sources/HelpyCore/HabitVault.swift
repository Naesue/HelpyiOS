import Foundation

/// The habit side of a Helpy vault: today's progress, and the +1 a tap makes. Helpy's own
/// `HabitIncrementAction` does both (`HelpyRuntime`); this side lists the habits to show.
public struct HabitVault {
    public static let sidecarPath = "_app/.sidecar/tasks-index.json"

    let files: VaultFiles

    public init(root: URL) {
        files = VaultFiles(root: root)
    }

    public var isHelpyVault: Bool { files.exists(Self.sidecarPath) }

    /// Each habit with Helpy's count of it: today for daily habits, this week for weekly ones.
    public func progress() throws -> [HabitProgress] {
        let sidecar = try Sidecar.read(from: files)
        return try progress(of: sidecar, from: runtime(sidecar))
    }

    /// Helpy writes the habit's next value into today's note; the progress after it comes
    /// from the same boot of Helpy's code.
    public func bump(_ name: String) throws -> [HabitProgress] {
        let sidecar = try Sidecar.read(from: files)
        let runtime = try runtime(sidecar)
        try runtime.increment(name)
        return try progress(of: sidecar, from: runtime)
    }

    /// A tile's tap: Helpy counts the habit, unless Helpy fills it itself (Anki's). Then there
    /// is nothing to write, and the redraw that follows every tap refreshes the widget.
    public func tap(_ name: String) throws {
        let runtime = try runtime(Sidecar.read(from: files))
        guard try !runtime.isAutomatic(name) else { return }
        try runtime.increment(name)
    }

    func runtime(_ sidecar: Sidecar) throws -> HelpyRuntime {
        try HelpyRuntime(host: HabitHost(files: files, sidecarText: sidecar.text))
    }

    private func progress(of sidecar: Sidecar, from runtime: HelpyRuntime) throws -> [HabitProgress] {
        let counts = try runtime.progress()
        return try sidecar.definitions.map { definition -> HabitProgress in
            guard let done = counts[definition.name] else { throw HelpyError.missingProgress(definition.name) }
            return HabitProgress(definition: definition, done: done)
        }
    }
}

/// `_app/.sidecar/tasks-index.json`, whose contract is Helpy's `vault/_app/sidecar-schema.md`: the
/// habit definitions Helpy's code reads through the adapter port, and her day the task tiles
/// draw (`HelpyDay`). Only schema 2 is understood.
struct Sidecar {
    struct Version: Decodable {
        let schema: Int
    }

    struct Payload: Decodable {
        struct Habits: Decodable {
            let definitions: [HabitDefinition]
        }

        let today: String
        let refreshedAt: String
        let tasks: [TaskRow]
        let events: [EventRow]
        /// Absent until Helpy publishes it (`HelpyError.dayNotPublished`).
        let day: DaySection?
        let habits: Habits
    }

    let text: String
    let payload: Payload

    var definitions: [HabitDefinition] { payload.habits.definitions }

    /// The schema is checked before the shape, since another schema may have another shape.
    static func read(from files: VaultFiles) throws -> Sidecar {
        try parse(files.read(HabitVault.sidecarPath))
    }

    static func parse(_ text: String) throws -> Sidecar {
        let data = Data(text.utf8)
        let schema = try JSONDecoder().decode(Version.self, from: data).schema
        guard schema == 2 else { throw HelpyError.unsupportedSidecarSchema(schema) }
        return Sidecar(text: text, payload: try JSONDecoder().decode(Payload.self, from: data))
    }
}
