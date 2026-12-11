import AppIntents
import HelpyCore
import WidgetKit

/// « Synchroniser les rappels », which her Shortcuts automation runs each time she leaves
/// Obsidian, without opening the app: the « Helpy » list follows Helpy's reminder plan, and the
/// urgent rappels still to create come back for the Shortcut, which alone can make a reminder
/// Urgent (README § Raccourci Rappels).
struct SyncRemindersIntent: AppIntent {
    static let title: LocalizedStringResource = "Synchroniser les rappels"
    static let openAppWhenRun = false

    func perform() async throws -> some IntentResult & ReturnsValue<[UrgentReminderEntity]> {
        let outcome = try await PhoneReminders.sync()
        return .result(value: outcome.urgentToCreate.map { UrgentReminderEntity($0) })
    }
}

/// An urgent rappel the Shortcut creates with « Ajouter un nouveau rappel », Urgent, in the
/// « Helpy » list, its key in the notes so the next sync finds it again.
struct UrgentReminderEntity: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Rappel urgent"
    static let defaultQuery = UrgentReminderQuery()

    /// Helpy's key line: one rappel at one moment.
    let id: String
    @Property(title: "Titre") var title: String
    @Property(title: "Moment") var moment: Date
    @Property(title: "Toute la journée") var isAllDay: Bool
    @Property(title: "Clé") var key: String

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(title)")
    }

    init(_ urgent: UrgentReminder) {
        id = urgent.key
        title = urgent.title
        moment = urgent.moment
        isAllDay = urgent.isAllDay
        key = urgent.key
    }
}

/// Shortcuts holds each urgent rappel whole, from the intent's result, so nothing looks one up.
struct UrgentReminderQuery: EntityQuery {
    func entities(for identifiers: [String]) async throws -> [UrgentReminderEntity] {
        throw HelpyError.urgentReminderLookedUp(identifiers.joined(separator: ", "))
    }
}

/// One sync of the « Helpy » list, from the intent or when the app opens.
enum PhoneReminders {
    /// Off the main thread, since the sync waits for EventKit's fetch.
    static func sync() async throws -> ReminderSyncOutcome {
        let outcome = try await Task.detached {
            let store = try await EventKitReminderStore.open()
            return try SharedContainer.current().withTaskVault { try ReminderSync(store: store, vault: $0).run() }
        }.value
        if outcome.completedTasks > 0 { WidgetCenter.shared.reloadAllTimelines() }
        return outcome
    }
}
