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
