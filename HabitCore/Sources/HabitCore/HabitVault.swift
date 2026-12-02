import Foundation

/// The habit side of a Helpy vault: today's progress, and the +1 a tap makes.
/// Ports `HabitIncrementAction.getProgress` and `increment` onto the vault's files.
public struct HabitVault {
    public static let sidecarPath = "_app/tasks-index.json"

    let files: VaultFiles
    let calendar: Calendar

    public init(root: URL, calendar: Calendar = .current) {
        files = VaultFiles(root: root)
        self.calendar = calendar
    }

    public var isHelpyVault: Bool { files.exists(Self.sidecarPath) }

    public func definitions() throws -> [HabitDefinition] {
        try Sidecar.decode(files.read(Self.sidecarPath)).habits.definitions
    }

    /// Daily habits count today's note (shifted by `day_start_hour`); weekly ones sum Monday to Sunday.
    public func progress(at now: Date) throws -> [HabitProgress] {
        let layout = try journalLayout()
        return try definitions().map { HabitProgress(definition: $0, done: try done($0, at: now, layout: layout)) }
    }

    /// Writes the habit's next value into today's note and returns it, as Helpy's `increment` does.
    @discardableResult
    public func bump(_ name: String, at now: Date) throws -> Int {
        let habit = try bumpableHabit(named: name)
        let path = try journalLayout().dailyNotePath(for: now, calendar: calendar)
        guard files.exists(path) else { throw HabitError.dailyNoteMissing(path) }
        var next = 0
        try files.update(path) { text in
            var note = DailyNote(text: text, path: path)
            next = try HabitRules.nextDailyValue(for: habit, current: note.countBeforeBump(of: name))
            try note.setCount(next, of: name)
            return note.text
        }
        return next
    }

    func journalLayout() throws -> JournalLayout {
        try JournalLayout.parse(configSource: files.read(JournalLayout.configPath))
    }

    func bumpableHabit(named name: String) throws -> HabitDefinition {
        guard let habit = try definitions().first(where: { $0.name == name }) else { throw HabitError.unknownHabit(name) }
        guard !habit.isAutomatic else { throw HabitError.automaticHabit(name) }
        return habit
    }

    func done(_ habit: HabitDefinition, at now: Date, layout: JournalLayout) throws -> Int {
        if try habit.frequency() == .weekly {
            return try layout.weekDailyPaths(containing: now, calendar: calendar).reduce(0) { try $0 + count(of: habit, inNoteAt: $1) }
        }
        let day = try HabitRules.effectiveDate(for: habit, at: now)
        return try count(of: habit, inNoteAt: layout.dailyNotePath(for: day, calendar: calendar))
    }

    /// A note that does not exist yet counts as 0, as in Helpy.
    func count(of habit: HabitDefinition, inNoteAt path: String) throws -> Int {
        guard files.exists(path) else { return 0 }
        return try DailyNote(text: files.read(path), path: path).count(of: habit.name)
    }
}

/// The part of `_app/tasks-index.json` the widget reads. Only schema 2 is understood.
struct Sidecar: Decodable {
    struct Habits: Decodable {
        let definitions: [HabitDefinition]
    }

    let schema: Int
    let habits: Habits

    static func decode(_ text: String) throws -> Sidecar {
        let sidecar = try JSONDecoder().decode(Sidecar.self, from: Data(text.utf8))
        guard sidecar.schema == 2 else { throw HabitError.unsupportedSidecarSchema(sidecar.schema) }
        return sidecar
    }
}
