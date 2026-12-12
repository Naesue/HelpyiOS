import EventKit
import Foundation
import HelpyCore

/// The « Helpy » list of Apple Reminders through EventKit, the list the PC also writes through
/// iCloud (Helpy's `ReminderCloudWriter`). Writes wait for `commit`, which saves them together.
final class EventKitReminderStore: ReminderStore {
    static let listTitle = "Helpy"

    private let store: EKEventStore
    private let list: EKCalendar
    /// What `reminders()` last read, by the id Helpy's diff names each one with.
    private var listed: [String: EKReminder] = [:]

    /// iOS asks her for full access the first time; a refusal stops every sync until she allows it.
    static func open() async throws -> EventKitReminderStore {
        let store = EKEventStore()
        guard try await store.requestFullAccessToReminders() else { throw HelpyError.remindersAccessDenied }
        return EventKitReminderStore(store: store, list: try helpyList(in: store))
    }

    private init(store: EKEventStore, list: EKCalendar) {
        self.store = store
        self.list = list
    }

    /// Created in the account new reminders go to, iCloud's on her phone, when it is missing.
    private static func helpyList(in store: EKEventStore) throws -> EKCalendar {
        let lists = store.calendars(for: .reminder).filter { $0.title == listTitle }
        guard lists.count < 2 else { throw HelpyError.reminderListAmbiguous(lists.count) }
        if let list = lists.first { return list }
        guard let source = store.defaultCalendarForNewReminders()?.source else { throw HelpyError.reminderListUncreatable }
        let list = EKCalendar(for: .reminder, eventStore: store)
        list.title = listTitle
        list.source = source
        try store.saveCalendar(list, commit: true)
        return list
    }

    /// Every open reminder, and those ticked in this window only, as Helpy's contract reads them
    /// (the PC's `TICKED_DAYS_READ`): the list's whole history is never fetched.
    static let tickedReadWindow: TimeInterval = 30 * 24 * 60 * 60

    func reminders() throws -> [ListedReminder] {
        let open = try fetch(store.predicateForIncompleteReminders(withDueDateStarting: nil, ending: nil, calendars: [list]))
        let tickedSince = Date(timeIntervalSinceNow: -Self.tickedReadWindow)
        let ticked = try fetch(store.predicateForCompletedReminders(withCompletionDateStarting: tickedSince, ending: nil, calendars: [list]))
        // Read open first: one ticked between the two reads comes back in both, and counts once, ticked.
        let tickedIds = Set(ticked.map(\.calendarItemIdentifier))
        let found = open.filter { !tickedIds.contains($0.calendarItemIdentifier) } + ticked
        listed = Dictionary(uniqueKeysWithValues: found.map { ($0.calendarItemIdentifier, $0) })
        return found.map { ListedReminder(id: $0.calendarItemIdentifier, notes: $0.notes, isCompleted: $0.isCompleted) }
    }

    private func fetch(_ predicate: NSPredicate) throws -> [EKReminder] {
        let answer = ReminderFetch()
        _ = store.fetchReminders(matching: predicate) { answer.finish($0) }
        guard let found = answer.wait() else { throw HelpyError.remindersUnreadable }
        return found
    }

    func create(_ content: ReminderContent) throws {
        let reminder = EKReminder(eventStore: store)
        reminder.calendar = list
        try save(content, into: reminder)
    }

    func update(_ id: String, to content: ReminderContent) throws {
        try save(content, into: reminder(id))
    }

    /// Read afresh rather than from `listed`, which still holds a reminder she deleted since the
    /// read: EventKit answers none for it.
    func restamp(_ id: String, notes: String) throws {
        guard let reminder = store.calendarItem(withIdentifier: id) as? EKReminder else { throw HelpyError.reminderMissing(id) }
        reminder.notes = notes
        try store.save(reminder, commit: false)
    }

    func remove(_ id: String) throws {
        try store.remove(reminder(id), commit: false)
    }

    func commit() throws {
        try store.commit()
    }

    private func reminder(_ id: String) throws -> EKReminder {
        guard let reminder = listed[id] else { throw HelpyError.reminderMissing(id) }
        return reminder
    }

    private func save(_ content: ReminderContent, into reminder: EKReminder) throws {
        reminder.title = content.title
        reminder.notes = content.notes
        reminder.url = content.link
        reminder.dueDateComponents = content.due
        reminder.alarms = content.alarms.map { EKAlarm(absoluteDate: $0) }
        try store.save(reminder, commit: false)
    }
}

/// EventKit answers a fetch on a queue of its own; the sync, never run on the main thread
/// (`PhoneReminders`), waits for it.
private final class ReminderFetch {
    private let answered = DispatchSemaphore(value: 0)
    private var reminders: [EKReminder]?

    func finish(_ reminders: [EKReminder]?) {
        self.reminders = reminders
        answered.signal()
    }

    func wait() -> [EKReminder]? {
        answered.wait()
        return reminders
    }
}
