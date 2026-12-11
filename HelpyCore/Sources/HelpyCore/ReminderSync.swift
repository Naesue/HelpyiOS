import Foundation

/// The « Helpy » list of Apple Reminders, as `ReminderSync` writes it: EventKit in the app
/// (`EventKitReminderStore`), a fake in the tests. Writes wait for `commit`.
public protocol ReminderStore {
    /// Every reminder of the list, ticked ones included.
    func reminders() throws -> [ListedReminder]
    func create(_ content: ReminderContent) throws
    func update(_ id: String, to content: ReminderContent) throws
    func remove(_ id: String) throws
    func commit() throws
}

/// A reminder of the list, as Helpy's diff reads it.
public struct ListedReminder: Encodable, Equatable {
    public let id: String
    public let notes: String?
    public let isCompleted: Bool

    public init(id: String, notes: String?, isCompleted: Bool) {
        self.id = id
        self.notes = notes
        self.isCompleted = isCompleted
    }
}

/// What one reminder carries, in EventKit's terms: `due` has no hour for an all-day reminder,
/// and one alarm rings at each of `alarms`.
public struct ReminderContent: Equatable {
    public let title: String
    /// Helpy's key line, which finds the reminder again.
    public let notes: String
    /// Opens the task in Obsidian.
    public let link: URL
    public let due: DateComponents
    public let alarms: [Date]
}

/// An urgent rappel for the Shortcut to create, Urgent, with `key` as its notes.
public struct UrgentReminder: Equatable {
    public let title: String
    /// When it rings: the day's first minute for an all-day one.
    public let moment: Date
    public let isAllDay: Bool
    public let key: String
}

public struct ReminderSyncOutcome: Equatable {
    public let urgentToCreate: [UrgentReminder]
    /// The tasks a ticked reminder completed.
    public let completedTasks: Int
}

/// One sync of the « Helpy » list with Helpy's reminder plan, on the phone alone: Helpy's diff
/// says what changes (`ReminderBridge`), this applies it. A ticked reminder completes its task
/// through Helpy's own done (`TaskActions`); a second pass then takes that task's other reminders
/// out at once, its urgent ones included, instead of at the next sync.
public struct ReminderSync {
    let store: ReminderStore
    let vault: TaskVault
    /// Reads Helpy's local moments in the phone's time zone.
    let calendar: Calendar

    public init(store: ReminderStore, vault: TaskVault, calendar: Calendar = .current) {
        self.store = store
        self.vault = vault
        self.calendar = calendar
    }

    public func run() throws -> ReminderSyncOutcome {
        let first = try pass()
        guard first.completedTasks > 0 else { return first }
        let second = try pass()
        return ReminderSyncOutcome(urgentToCreate: second.urgentToCreate, completedTasks: first.completedTasks + second.completedTasks)
    }

    private func pass() throws -> ReminderSyncOutcome {
        let diff = try vault.reminderDiff(store.reminders())
        let urgent = try diff.urgentToCreate.map { try urgentReminder($0) }
        try write(diff)
        for completion in diff.completions { _ = try vault.complete(completion.path) }
        return ReminderSyncOutcome(urgentToCreate: urgent, completedTasks: diff.completions.count)
    }

    /// Every moment is read before the first write: one Helpy cannot have meant fails the pass
    /// with nothing written.
    private func write(_ diff: ReminderDiff) throws {
        let updates = try diff.updates.map { ($0.id, try content(of: $0.reminder)) }
        let creates = try diff.creates.map { try content(of: $0) }
        for removal in diff.removals { try store.remove(removal.id) }
        for (id, content) in updates { try store.update(id, to: content) }
        for reminder in creates { try store.create(reminder) }
        try store.commit()
    }

    private func content(of reminder: WantedReminder) throws -> ReminderContent {
        var due = try Self.components(reminder.date, reminder.time)
        if reminder.time != nil { due.timeZone = calendar.timeZone }
        let alarms = try reminder.alarms.map { alarm in
            let parts = alarm.split(separator: "T", omittingEmptySubsequences: false).map(String.init)
            guard parts.count == 2 else { throw HelpyError.reminderMomentUnreadable(alarm) }
            return try date(of: Self.components(parts[0], parts[1]), reading: alarm)
        }
        return ReminderContent(title: reminder.title, notes: reminder.notes, link: ObsidianLink.task(at: reminder.path).url, due: due, alarms: alarms)
    }

    private func urgentReminder(_ reminder: WantedReminder) throws -> UrgentReminder {
        let moment = try date(of: Self.components(reminder.date, reminder.time), reading: "\(reminder.date) \(reminder.time ?? "")")
        return UrgentReminder(title: reminder.title, moment: moment, isAllDay: reminder.time == nil, key: reminder.notes)
    }

    private func date(of components: DateComponents, reading moment: String) throws -> Date {
        guard let date = calendar.date(from: components) else { throw HelpyError.reminderMomentUnreadable(moment) }
        return date
    }

    /// `YYYY-MM-DD`, and `HH:MM` when the moment has an hour.
    static func components(_ date: String, _ time: String?) throws -> DateComponents {
        let day = date.split(separator: "-", omittingEmptySubsequences: false).compactMap { Int($0) }
        let clock = time.map { $0.split(separator: ":", omittingEmptySubsequences: false).compactMap { Int($0) } }
        guard day.count == 3, clock == nil || clock?.count == 2 else {
            throw HelpyError.reminderMomentUnreadable([date, time].compactMap { $0 }.joined(separator: " "))
        }
        return DateComponents(year: day[0], month: day[1], day: day[2], hour: clock?[0], minute: clock?[1])
    }
}
