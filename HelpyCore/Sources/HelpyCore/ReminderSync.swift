import Foundation
import os

/// The « Helpy » list of Apple Reminders, as `ReminderSync` writes it: EventKit in the app
/// (`EventKitReminderStore`), a fake in the tests. Writes wait for `commit`.
public protocol ReminderStore {
    /// Every open reminder of the list, and the ticked ones Helpy's contract reads (EventKit's
    /// store: those ticked in the last 30 days).
    func reminders() throws -> [ListedReminder]
    func create(_ content: ReminderContent) throws
    func update(_ id: String, to content: ReminderContent) throws
    /// Sets only the notes of the same reminder: a delivered or snoozed one stays as it is. One
    /// gone from the list since the read throws `HelpyError.reminderMissing`.
    func restamp(_ id: String, notes: String) throws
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

/// An urgent rappel for the Shortcut to create, Urgent, with `link` as its URL and `key` as its notes.
public struct UrgentReminder: Equatable, Sendable {
    public let title: String
    /// When it rings: `09:00` for a date-only task, or the rappel's local moment.
    public let moment: Date
    public let isAllDay: Bool
    /// Opens the task in Obsidian.
    public let link: URL
    /// Helpy's key line, written into the reminder's notes so the next sync finds it again.
    /// The Shortcut attaches `link` separately as the reminder's URL pill (`Lien`).
    public let key: String
}

/// A task with a rappel Helpy cannot read, as Helpy's diff names it: its reminders stay as they
/// are, and every other task still syncs.
public struct ReminderTaskError: Decodable, Equatable, Sendable {
    public let uuid: String
    public let path: String
    /// Helpy's sentence, naming the task.
    public let why: String
}

public struct ReminderSyncOutcome: Equatable, Sendable {
    public let urgentToCreate: [UrgentReminder]
    /// The tasks a ticked reminder completed.
    public let completedTasks: Int
    public let errors: [ReminderTaskError]
}

/// What runs a sync. On the phone an urgent rappel that changes is removed, then listed in
/// `urgentToCreate`, and only the Shortcut can create it again, Urgent.
public enum ReminderSyncTrigger: Sendable {
    /// The app opening: it keeps every reminder of a task with an urgent rappel to create and
    /// returns none, leaving them to the Shortcut's next run. It restamps urgent reminders too,
    /// since setting notes needs no Shortcut.
    case appOpened
    /// « Synchroniser les rappels »: the whole diff, its urgent rappels returned for the Shortcut.
    case shortcut
}

/// Runs the phone's syncs one after the other. The app opening and the Shortcut can start one
/// together: two syncs reading one list would complete a ticked task twice (a recurring task then
/// jumps two occurrences) and create each missing reminder twice. Each waits for the syncs queued
/// before it to end, failed or not, then reads the list afresh.
public actor ReminderSyncQueue {
    /// The queue every sync of the app's process goes through.
    public static let phone = ReminderSyncQueue()

    private var last: Task<Void, Never>?

    /// Runs `sync` off the main thread once the sync queued before it has ended.
    public func run<Outcome: Sendable>(_ sync: @escaping @Sendable () async throws -> Outcome) async throws -> Outcome {
        let previous = last
        let current = Task.detached { () async throws -> Outcome in
            _ = await previous?.value
            return try await sync()
        }
        last = Task.detached { _ = await current.result }
        return try await current.value
    }
}

/// One sync of the « Helpy » list with Helpy's reminder plan, on the phone alone: Helpy's diff
/// says what changes (`ReminderBridge`), this applies it. A ticked reminder completes its task
/// through Helpy's own done (`TaskActions`); a second pass then takes that task's other reminders
/// out at once, its urgent ones included, instead of at the next sync. A task Helpy names in the
/// diff's `errors` is in none of its changes, so it never stops the others.
public struct ReminderSync {
    let store: ReminderStore
    let vault: TaskVault
    /// Reads Helpy's local moments in the phone's time zone.
    let calendar: Calendar
    /// Where a restamp of a reminder gone since the read is reported: the unified log in the app.
    let logError: (String) -> Void

    public init(store: ReminderStore, vault: TaskVault, calendar: Calendar = .current) {
        self.init(store: store, vault: vault, calendar: calendar) {
            Logger(subsystem: "HelpyCore", category: "Rappels").error("\($0, privacy: .public)")
        }
    }

    init(store: ReminderStore, vault: TaskVault, calendar: Calendar, logError: @escaping (String) -> Void) {
        self.store = store
        self.vault = vault
        self.calendar = calendar
        self.logError = logError
    }

    public func run(_ trigger: ReminderSyncTrigger) throws -> ReminderSyncOutcome {
        let first = try pass(trigger)
        guard first.completedTasks > 0 else { return first }
        let second = try pass(trigger)
        return ReminderSyncOutcome(urgentToCreate: second.urgentToCreate, completedTasks: first.completedTasks + second.completedTasks, errors: second.errors)
    }

    private func pass(_ trigger: ReminderSyncTrigger) throws -> ReminderSyncOutcome {
        let seenBefore = try vault.seenReminderTasks.load()
        let diff = try vault.reminderDiff(store.reminders(), seenUuids: seenBefore)
        let urgent: [UrgentReminder] = try trigger == .shortcut ? diff.urgentToCreate.map { try urgentReminder($0) } : []
        try write(diff, removing: trigger == .shortcut ? diff.removals : diff.removalsKeepingUrgentChanges)
        if diff.seenUuids != seenBefore { try vault.seenReminderTasks.save(diff.seenUuids) }
        for completion in diff.completions { _ = try vault.complete(completion.path) }
        return ReminderSyncOutcome(urgentToCreate: urgent, completedTasks: diff.completions.count, errors: diff.errors)
    }

    /// Every moment is read before the first write: one Helpy cannot have meant fails the pass
    /// with nothing written.
    private func write(_ diff: ReminderDiff, removing removals: [ReminderDiff.Removal]) throws {
        let updates = try diff.updates.map { ($0.id, try content(of: $0.reminder)) }
        let creates = try diff.creates.map { try content(of: $0) }
        for removal in removals { try store.remove(removal.id) }
        for (id, content) in updates { try store.update(id, to: content) }
        for restamp in diff.restamps { try apply(restamp) }
        for reminder in creates { try store.create(reminder) }
        try store.commit()
    }

    /// A reminder she deleted since the read has no key line left to move: the next pass reads
    /// the list without it, and the other changes still land.
    private func apply(_ restamp: ReminderDiff.Restamp) throws {
        do {
            try store.restamp(restamp.id, notes: restamp.notes)
        } catch HelpyError.reminderMissing(let id) {
            logError(HelpyError.reminderMissing(id).message)
        }
    }

    private func content(of reminder: WantedReminder) throws -> ReminderContent {
        var due = try Self.components(reminder.date, reminder.time)
        if reminder.time != nil { due.timeZone = calendar.timeZone }
        let alarms = try reminder.alarms.map { alarm in
            let parts = alarm.split(separator: "T", omittingEmptySubsequences: false).map(String.init)
            guard parts.count == 2 else { throw HelpyError.reminderMomentUnreadable(alarm) }
            return try date(of: Self.components(parts[0], parts[1]), reading: alarm)
        }
        // iOS Reminders ignores `EKReminder.url`; placing the deep link on line 1
        // above Helpy's key line keeps it tappable and preserved across restamps.
        let link = ObsidianLink.task(at: reminder.path).url
        return ReminderContent(title: reminder.title, notes: "\(link.absoluteString)\n\(reminder.notes)", link: link, due: due, alarms: alarms)
    }

    private func urgentReminder(_ reminder: WantedReminder) throws -> UrgentReminder {
        let moment = try date(of: Self.components(reminder.date, reminder.time), reading: "\(reminder.date) \(reminder.time ?? "")")
        return UrgentReminder(
            title: reminder.title,
            moment: moment,
            isAllDay: reminder.time == nil,
            link: ObsidianLink.task(at: reminder.path).url,
            key: reminder.notes
        )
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

private extension ReminderDiff {
    /// The removals the app can make without the Shortcut: none for a task with an urgent rappel
    /// to create, whose old urgent reminder Helpy's diff removes only to list it again (or under
    /// another slot when its offset changed).
    var removalsKeepingUrgentChanges: [Removal] {
        let tasksWithUrgentToCreate = Set(urgentToCreate.map(\.uuid))
        return removals.filter { !tasksWithUrgentToCreate.contains($0.uuid) }
    }
}
