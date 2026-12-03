import Foundation

/// The habit side of a Helpy vault: today's progress, and the +1 a tap makes. Helpy's own
/// `HabitIncrementAction` does both (`HelpyRuntime`); this side lists the habits to show.
public struct HabitVault {
    public static let sidecarPath = "_app/tasks-index.json"

    let files: VaultFiles

    public init(root: URL) {
        files = VaultFiles(root: root)
    }

    public var isHelpyVault: Bool { files.exists(Self.sidecarPath) }

    /// Each habit with Helpy's count of it: today for daily habits, this week for weekly ones.
    public func progress() throws -> [HabitProgress] {
        let sidecar = try Sidecar.read(from: files)
        let counts = try runtime(sidecar).progress()
        return try sidecar.definitions.map { definition -> HabitProgress in
            guard let done = counts[definition.name] else { throw HelpyError.missingProgress(definition.name) }
            return HabitProgress(definition: definition, done: done)
        }
    }

    /// Helpy writes the habit's next value into today's note.
    public func bump(_ name: String) throws {
        try runtime(Sidecar.read(from: files)).increment(name)
    }

    func runtime(_ sidecar: Sidecar) throws -> HelpyRuntime {
        try HelpyRuntime(host: HabitHost(files: files, sidecarText: sidecar.text))
    }
}

/// `_app/tasks-index.json`, whose habit definitions Helpy's code reads through the adapter
/// port and the widget shows. Only schema 2 is understood.
struct Sidecar {
    struct Payload: Decodable {
        struct Habits: Decodable {
            let definitions: [HabitDefinition]
        }

        let schema: Int
        let habits: Habits
    }

    let text: String
    let definitions: [HabitDefinition]

    static func read(from files: VaultFiles) throws -> Sidecar {
        let text = try files.read(HabitVault.sidecarPath)
        let payload = try JSONDecoder().decode(Payload.self, from: Data(text.utf8))
        guard payload.schema == 2 else { throw HelpyError.unsupportedSidecarSchema(payload.schema) }
        return Sidecar(text: text, definitions: payload.habits.definitions)
    }
}
