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
        return try sidecar.decode(Sidecar.HabitSection.self).habits.definitions.map { definition -> HabitProgress in
            guard let done = counts[definition.name] else { throw HelpyError.missingProgress(definition.name) }
            return HabitProgress(definition: definition, done: done)
        }
    }
}

/// `_app/tasks-index.json`, whose contract is Helpy's `vault/_app/sidecar-schema.md`: the
/// habit definitions Helpy's code reads through the adapter port, and her day the task tiles
/// draw (`HelpyDay`). Only schema 2 is understood.
///
/// Each reader decodes only its own section, so a task or event row the habit tile never reads
/// (a `name: 2024` that is a number) cannot turn it red.
struct Sidecar {
    struct Version: Decodable {
        let schema: Int
    }

    /// `SidecarIndex.WRITER_VERSION` of the refresh that wrote the index, absent before Helpy wrote it.
    struct Writer: Decodable {
        let writerVersion: Int?
    }

    /// The oldest Helpy whose `day` carries every field the tiles read: version 5 added
    /// « Continuer »'s `duringLabel` and `duringTier`.
    static let dayWriterVersion = 6

    struct HabitSection: Decodable {
        struct Habits: Decodable {
            let definitions: [HabitDefinition]
        }

        let habits: Habits
    }

    struct DayPayload: Decodable {
        let today: String
        let refreshedAt: String
        let tasks: [TaskRow]
        let events: [EventRow]
        /// Absent until Helpy publishes it (`HelpyError.dayNotPublished`).
        let day: DaySection?
    }

    let text: String

    /// The schema is checked before any section, since another schema may have another shape.
    static func read(from files: VaultFiles) throws -> Sidecar {
        let text = try files.read(HabitVault.sidecarPath)
        let schema = try JSONDecoder().decode(Version.self, from: Data(text.utf8)).schema
        guard schema == 2 else { throw HelpyError.unsupportedSidecarSchema(schema) }
        return Sidecar(text: text)
    }

    func decode<Section: Decodable>(_ section: Section.Type) throws -> Section {
        try JSONDecoder().decode(section, from: Data(text.utf8))
    }

    /// Her day, once the index is known to come from a Helpy that publishes all of it: an older
    /// one lacks fields, and its decoding error would not say why.
    func decodeDay() throws -> DayPayload {
        let written = try decode(Writer.self).writerVersion
        guard let written, written >= Self.dayWriterVersion else {
            throw HelpyError.dayWrittenByOlderHelpy(written: written, needed: Self.dayWriterVersion)
        }
        return try decode(DayPayload.self)
    }
}
