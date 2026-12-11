import XCTest
@testable import HelpyCore

/// `ReminderSync` applying the diffs a stand-in bridge answers (`Fixtures.bridge`) to a list in
/// memory: what reaches the list, the Shortcut and the task. Which reminder changes, and when it
/// rings, is Helpy's diff, tested in Helpy (`TaskReminderSync.test.js`) and run against the real
/// bundle by `scripts/check-helpy-bridge.mjs`.
final class ReminderSyncTests: XCTestCase {
    static let task = "---\ntype: task\nstatus: todo\n---\nBody\n"
    static let path = "Tâches/abc.md"
    static let key = "helpy:abc:normal:1764748800000:0a1b2c3d"
    static let paris = TimeZone(identifier: "Europe/Paris")!

    /// A reminder of « Écrire » as Helpy's diff hands it over, due on 2026-12-03 at `time`.
    static func wanted(time: String? = "14:00", alarms: [String] = [], notes: String = ReminderSyncTests.key) -> [String: Any] {
        ["uuid": "abc", "path": ReminderSyncTests.path, "title": "Écrire", "slot": "normal", "isUrgent": false, "date": "2026-12-03",
         "time": time.map { $0 as Any } ?? NSNull(), "alarms": alarms, "stamp": 1_764_748_800_000, "fingerprint": "0a1b2c3d", "notes": notes]
    }

    static func diff(creates: [[String: Any]] = [], updates: [[String: Any]] = [], removals: [[String: Any]] = [],
                     completions: [[String: Any]] = [], urgentToCreate: [[String: Any]] = []) -> [String: Any] {
        ["creates": creates, "updates": updates, "removals": removals, "completions": completions, "urgentToCreate": urgentToCreate]
    }

    /// One sync over a vault holding the task, against a list holding `listed`.
    func sync(_ diffs: [[String: Any]], listed: [ListedReminder] = []) throws -> (outcome: ReminderSyncOutcome, store: FakeReminderStore, root: URL) {
        let (vault, root) = try Fixtures.reminderVault(diffs: diffs, [Self.path: Self.task])
        let store = FakeReminderStore(listed)
        let outcome = try ReminderSync(store: store, vault: vault, calendar: Fixtures.calendar).run()
        return (outcome, store, root)
    }

    func content(due: DateComponents, alarms: [Date] = []) -> ReminderContent {
        ReminderContent(title: "Écrire", notes: Self.key, link: URL(string: "obsidian://helpy-open-task?uuid=abc")!, due: due, alarms: alarms)
    }

    /// What each pass handed the stand-in bridge's diff.
    func seen(_ root: URL) throws -> [Seen] {
        try JSONDecoder().decode([Seen].self, from: Data(contentsOf: root.appendingPathComponent("Fake/reminders-seen.json")))
    }

    func testACreateCarriesItsKeyLineTheTasksLinkAndOneAlarmPerRappel() throws {
        let (_, store, _) = try sync([Self.diff(creates: [Self.wanted(alarms: ["2026-12-03T13:45", "2026-12-03T14:00"])])])
        let due = DateComponents(timeZone: Self.paris, year: 2026, month: 12, day: 3, hour: 14, minute: 0)
        XCTAssertEqual(store.created, [content(due: due, alarms: [Fixtures.date(2026, 12, 3, 13, 45), Fixtures.date(2026, 12, 3, 14, 0)])])
        XCTAssertEqual(store.commits, 1)
    }

    func testADateOnlyTaskIsAnAllDayReminderWithoutAlarm() throws {
        let (_, store, _) = try sync([Self.diff(creates: [Self.wanted(time: nil)])])
        XCTAssertEqual(store.created, [content(due: DateComponents(year: 2026, month: 12, day: 3))])
    }

    func testAnUpdateMovesTheReminderHelpyNamed() throws {
        let moved = Self.wanted(time: "16:30", alarms: ["2026-12-03T16:30"])
        let listed = [ListedReminder(id: "r1", notes: Self.key, isCompleted: false)]
        let (_, store, _) = try sync([Self.diff(updates: [["id": "r1", "reminder": moved]])], listed: listed)
        let due = DateComponents(timeZone: Self.paris, year: 2026, month: 12, day: 3, hour: 16, minute: 30)
        XCTAssertEqual(store.updated, [FakeReminderStore.Update(id: "r1", content: content(due: due, alarms: [Fixtures.date(2026, 12, 3, 16, 30)]))])
        XCTAssertEqual(store.created, [])
    }

    func testARemovalRemovesTheReminderHelpyNamed() throws {
        let listed = [ListedReminder(id: "r1", notes: Self.key, isCompleted: false)]
        let (_, store, _) = try sync([Self.diff(removals: [["id": "r1", "uuid": "abc", "slot": "normal"]])], listed: listed)
        XCTAssertEqual(store.removed, ["r1"])
        XCTAssertEqual(store.commits, 1)
    }

    func testAnUrgentRappelGoesToTheShortcutNeverToTheList() throws {
        let urgentKey = "helpy:abc:-PT15M:1764748800000:99aa88bb"
        let urgent = Self.wanted(time: "13:45", alarms: ["2026-12-03T13:45"], notes: urgentKey)
        let (outcome, store, _) = try sync([Self.diff(urgentToCreate: [urgent])])
        let expected = UrgentReminder(title: "Écrire", moment: Fixtures.date(2026, 12, 3, 13, 45), isAllDay: false, key: urgentKey)
        XCTAssertEqual(outcome.urgentToCreate, [expected])
        XCTAssertEqual(store.created, [])
    }

    func testATickedReminderCompletesItsTaskThenASecondPassTakesItsOtherRemindersOut() throws {
        let listed = [
            ListedReminder(id: "ticked", notes: Self.key, isCompleted: true),
            ListedReminder(id: "urgent", notes: "helpy:abc:-PT15M:1764748800000:99aa88bb", isCompleted: false),
        ]
        let diffs = [
            Self.diff(completions: [["uuid": "abc", "path": Self.path]]),
            Self.diff(removals: [["id": "urgent", "uuid": "abc", "slot": "-PT15M"]]),
        ]
        let (outcome, store, root) = try sync(diffs, listed: listed)
        XCTAssertTrue(try String(contentsOf: root.appendingPathComponent(Self.path), encoding: .utf8).contains("\nstatus: done\n"))
        XCTAssertEqual(outcome.completedTasks, 1)
        XCTAssertEqual(store.removed, ["urgent"], "a ticked reminder stays: no writer touches one")
        XCTAssertEqual(try seen(root).count, 2)
    }

    func testTheListReachesHelpysDiffAsThePhonesWithEachTickABoolean() throws {
        let listed = [ListedReminder(id: "r1", notes: Self.key, isCompleted: true), ListedReminder(id: "hers", notes: nil, isCompleted: false)]
        let (_, _, root) = try sync([Self.diff()], listed: listed)
        let reminders = [Seen.Reminder(id: "r1", notes: Self.key, isCompleted: true), Seen.Reminder(id: "hers", notes: nil, isCompleted: false)]
        XCTAssertEqual(try seen(root), [Seen(reminders: reminders, writer: "phone")])
    }

    func testAMomentHelpyCannotHaveMeantFailsBeforeAnythingIsWritten() throws {
        let diff = Self.diff(creates: [Self.wanted(), Self.wanted(alarms: ["demain"])], removals: [["id": "r1", "uuid": "abc", "slot": "normal"]])
        let (vault, _) = try Fixtures.reminderVault(diffs: [diff], [Self.path: Self.task])
        let store = FakeReminderStore([])
        XCTAssertThrowsError(try ReminderSync(store: store, vault: vault, calendar: Fixtures.calendar).run()) {
            XCTAssertEqual($0 as? HelpyError, .reminderMomentUnreadable("demain"))
        }
        XCTAssertEqual(store.removed, [])
        XCTAssertEqual(store.commits, 0)
    }

    func testABundleSyncHasNotUpdatedYetFailsNamingTheMissingBridge() throws {
        let (vault, root) = try Fixtures.reminderVault(diffs: [], [Self.path: Self.task])
        try "var HelpyIOSBridge = {};".write(to: root.appendingPathComponent(Fixtures.bridgePath), atomically: true, encoding: .utf8)
        XCTAssertThrowsError(try ReminderSync(store: FakeReminderStore([]), vault: vault, calendar: Fixtures.calendar).run()) {
            XCTAssertTrue(HelpyError.describe($0).contains("n’a pas createReminderBridge"), HelpyError.describe($0))
        }
    }

    func testAnAnswerThatIsNoDiffFailsLoud() throws {
        XCTAssertThrowsError(try sync([["creates": "aucun"]])) {
            guard case .reminderDiffUnreadable(_)? = $0 as? HelpyError else { return XCTFail(HelpyError.describe($0)) }
        }
    }
}

/// What the stand-in bridge's diff received, as `Fake/reminders-seen.json` keeps it.
struct Seen: Decodable, Equatable {
    struct Reminder: Decodable, Equatable {
        let id: String
        let notes: String?
        /// Decoding fails on a number: Helpy's diff compares `isCompleted === true`.
        let isCompleted: Bool
    }

    let reminders: [Reminder]
    let writer: String
}

/// The « Helpy » list in memory: what `ReminderSync` wrote, in order.
final class FakeReminderStore: ReminderStore {
    struct Update: Equatable {
        let id: String
        let content: ReminderContent
    }

    let listed: [ListedReminder]
    private(set) var created: [ReminderContent] = []
    private(set) var updated: [Update] = []
    private(set) var removed: [String] = []
    private(set) var commits = 0

    init(_ listed: [ListedReminder]) {
        self.listed = listed
    }

    func reminders() throws -> [ListedReminder] { listed }
    func create(_ content: ReminderContent) throws { created.append(content) }
    func update(_ id: String, to content: ReminderContent) throws { updated.append(Update(id: id, content: content)) }
    func remove(_ id: String) throws { removed.append(id) }
    func commit() throws { commits += 1 }
}
