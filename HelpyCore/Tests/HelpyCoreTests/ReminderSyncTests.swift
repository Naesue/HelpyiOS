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

    static func diff(creates: [[String: Any]] = [], updates: [[String: Any]] = [], restamps: [[String: Any]] = [], removals: [[String: Any]] = [],
                     completions: [[String: Any]] = [], urgentToCreate: [[String: Any]] = [], errors: [[String: Any]] = [],
                     seenUuids: [String] = []) -> [String: Any] {
        ["creates": creates, "updates": updates, "restamps": restamps, "removals": removals, "completions": completions,
         "urgentToCreate": urgentToCreate, "errors": errors, "seenUuids": seenUuids]
    }

    /// The key line « Écrire » had before its last edit, which left its rappels alone.
    static let olderKey = "helpy:abc:normal:1764662400000:0a1b2c3d"
    static let olderUrgentKey = "helpy:abc:-PT15M:1764662400000:99aa88bb"

    static let urgentKey = "helpy:abc:-PT15M:1764748800000:99aa88bb"

    /// The urgent rappel of « Écrire », 15 minutes before its hour.
    static func urgent() -> [String: Any] {
        wanted(time: "13:45", alarms: ["2026-12-03T13:45"], notes: urgentKey)
    }

    /// One sync over a vault holding the task, against a list holding `listed`.
    func sync(_ diffs: [[String: Any]], listed: [ListedReminder] = [], trigger: ReminderSyncTrigger = .shortcut) throws -> (outcome: ReminderSyncOutcome, store: FakeReminderStore, root: URL) {
        let (vault, root) = try Fixtures.reminderVault(diffs: diffs, [Self.path: Self.task])
        let store = FakeReminderStore(listed)
        let outcome = try ReminderSync(store: store, vault: vault, calendar: Fixtures.calendar).run(trigger)
        return (outcome, store, root)
    }

    static let link = URL(string: "obsidian://helpy-open-task?uuid=abc")!
    static let notesWithLink = "\(link.absoluteString)\n\(key)"
    static let urgentNotesWithLink = "\(link.absoluteString)\n\(urgentKey)"

    func content(due: DateComponents, alarms: [Date] = []) -> ReminderContent {
        ReminderContent(title: "Écrire", notes: Self.notesWithLink, link: Self.link, due: due, alarms: alarms)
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

    func testARestampSetsOnlyTheNotesOfTheSameReminder() throws {
        let listed = [ListedReminder(id: "r1", notes: "Apporter le stylo\n\(Self.olderKey)", isCompleted: false)]
        let notes = "Apporter le stylo\n\(Self.key)"
        let (_, store, _) = try sync([Self.diff(restamps: [["id": "r1", "uuid": "abc", "slot": "normal", "notes": notes]])], listed: listed)
        XCTAssertEqual(store.restamped, [FakeReminderStore.Restamp(id: "r1", notes: notes)])
        XCTAssertEqual(store.updated, [])
        XCTAssertEqual(store.removed, [])
        XCTAssertEqual(store.created, [])
        XCTAssertEqual(store.commits, 1)
    }

    func testTheAppOpeningRestampsAnUrgentReminderWithoutTheShortcut() throws {
        let listed = [ListedReminder(id: "urgent", notes: Self.olderUrgentKey, isCompleted: false)]
        let restamp: [String: Any] = ["id": "urgent", "uuid": "abc", "slot": "-PT15M", "notes": Self.urgentKey]
        let (outcome, store, _) = try sync([Self.diff(restamps: [restamp])], listed: listed, trigger: .appOpened)
        XCTAssertEqual(store.restamped, [FakeReminderStore.Restamp(id: "urgent", notes: Self.urgentKey)])
        XCTAssertEqual(store.removed, [])
        XCTAssertEqual(store.created, [])
        XCTAssertEqual(outcome.urgentToCreate, [])
    }

    func testARestampOfAReminderGoneSinceTheReadLogsOneErrorAndTheRestStillApply() throws {
        let listed = [
            ListedReminder(id: "gone", notes: Self.olderUrgentKey, isCompleted: false),
            ListedReminder(id: "r1", notes: Self.olderKey, isCompleted: false),
            ListedReminder(id: "old", notes: "helpy:def:normal:1764748800000:0a1b2c3d", isCompleted: false),
        ]
        let diff = Self.diff(creates: [Self.wanted()],
                             restamps: [["id": "gone", "uuid": "abc", "slot": "-PT15M", "notes": Self.urgentKey],
                                        ["id": "r1", "uuid": "abc", "slot": "normal", "notes": Self.key]],
                             removals: [["id": "old", "uuid": "def", "slot": "normal"]])
        let (vault, _) = try Fixtures.reminderVault(diffs: [diff], [Self.path: Self.task])
        let store = FakeReminderStore(listed, vanished: ["gone"])
        var logged: [String] = []
        _ = try ReminderSync(store: store, vault: vault, calendar: Fixtures.calendar) { logged.append($0) }.run(.shortcut)
        XCTAssertEqual(logged, [HelpyError.reminderMissing("gone").message])
        XCTAssertEqual(store.restamped, [FakeReminderStore.Restamp(id: "r1", notes: Self.key)])
        XCTAssertEqual(store.removed, ["old"])
        XCTAssertEqual(store.created.count, 1)
        XCTAssertEqual(store.commits, 1)
    }

    func testABridgeDiffCarryingRestampsDecodes() throws {
        let restamp: [String: Any] = ["id": "r1", "uuid": "Écrire la lettre", "slot": "normal", "notes": "Apporter le stylo\nhelpy:Écrire la lettre:normal:1764748800000:0a1b2c3d"]
        let diff = try JSONDecoder().decode(ReminderDiff.self, from: JSONSerialization.data(withJSONObject: Self.diff(restamps: [restamp])))
        XCTAssertEqual(diff.restamps, [ReminderDiff.Restamp(id: "r1", uuid: "Écrire la lettre", slot: "normal",
                                                            notes: "Apporter le stylo\nhelpy:Écrire la lettre:normal:1764748800000:0a1b2c3d")])
    }

    func testAnUrgentRappelGoesToTheShortcutNeverToTheList() throws {
        let (outcome, store, _) = try sync([Self.diff(urgentToCreate: [Self.urgent()])])
        let expected = UrgentReminder(
            title: "Écrire",
            moment: Fixtures.date(2026, 12, 3, 13, 45),
            isAllDay: false,
            link: Self.link,
            key: Self.urgentNotesWithLink
        )
        XCTAssertEqual(outcome.urgentToCreate, [expected])
        XCTAssertEqual(store.created, [])
    }

    func testATickedReminderCompletesItsTaskThenASecondPassTakesItsOtherRemindersOut() throws {
        try assertATickedReminderCompletesItsTask(.shortcut)
    }

    func testTheAppOpeningCompletesATickedTaskAndTakesItsUrgentReminderOut() throws {
        try assertATickedReminderCompletesItsTask(.appOpened)
    }

    func assertATickedReminderCompletesItsTask(_ trigger: ReminderSyncTrigger) throws {
        let listed = [
            ListedReminder(id: "ticked", notes: Self.key, isCompleted: true),
            ListedReminder(id: "urgent", notes: Self.urgentKey, isCompleted: false),
        ]
        let diffs = [
            Self.diff(completions: [["uuid": "abc", "path": Self.path]]),
            Self.diff(removals: [["id": "urgent", "uuid": "abc", "slot": "-PT15M"]]),
        ]
        let (outcome, store, root) = try sync(diffs, listed: listed, trigger: trigger)
        XCTAssertTrue(try String(contentsOf: root.appendingPathComponent(Self.path), encoding: .utf8).contains("\nstatus: done\n"))
        XCTAssertEqual(outcome.completedTasks, 1)
        XCTAssertEqual(store.removed, ["urgent"], "a ticked reminder stays: no writer touches one")
        XCTAssertEqual(try seen(root).count, 2)
    }

    /// An urgent rappel that moved, as Helpy's diff tells the phone: its reminder removed and the
    /// rappel listed again for the Shortcut, beside another task's reminder to remove and a create.
    static func movedUrgentDiff() -> [String: Any] {
        diff(creates: [wanted()],
             removals: [["id": "urgent", "uuid": "abc", "slot": "-PT15M"], ["id": "gone", "uuid": "def", "slot": "normal"]],
             urgentToCreate: [urgent()])
    }

    static let movedUrgentListed = [
        ListedReminder(id: "urgent", notes: "helpy:abc:-PT15M:1764662400000:11223344", isCompleted: false),
        ListedReminder(id: "gone", notes: "helpy:def:normal:1764748800000:0a1b2c3d", isCompleted: false),
    ]

    func testTheShortcutAppliesAnUrgentChangeWholeAndReturnsTheRappel() throws {
        let (outcome, store, _) = try sync([Self.movedUrgentDiff()], listed: Self.movedUrgentListed, trigger: .shortcut)
        XCTAssertEqual(store.removed, ["urgent", "gone"])
        XCTAssertEqual(outcome.urgentToCreate.map(\.key), [Self.urgentNotesWithLink])
        XCTAssertEqual(outcome.urgentToCreate.map(\.link), [Self.link])
        XCTAssertEqual(store.created.count, 1)
    }

    func testTheAppOpeningLeavesAnUrgentChangeToTheShortcutAndSyncsTheRest() throws {
        let (outcome, store, _) = try sync([Self.movedUrgentDiff()], listed: Self.movedUrgentListed, trigger: .appOpened)
        XCTAssertEqual(store.removed, ["gone"], "the urgent reminder stays until the Shortcut can create it again")
        XCTAssertEqual(outcome.urgentToCreate, [])
        XCTAssertEqual(store.created.count, 1)
        XCTAssertEqual(store.commits, 1)
    }

    func testATaskHelpyCannotReadIsNamedWhileTheOthersSync() throws {
        let why = "« Lire » : rappel illisible"
        let unreadable: [String: Any] = ["uuid": "bad", "path": "Tâches/bad.md", "why": why]
        let (outcome, store, _) = try sync([Self.diff(creates: [Self.wanted()], urgentToCreate: [Self.urgent()], errors: [unreadable])])
        XCTAssertEqual(outcome.errors, [ReminderTaskError(uuid: "bad", path: "Tâches/bad.md", why: why)])
        XCTAssertEqual(outcome.urgentToCreate.map(\.key), [Self.urgentNotesWithLink])
        XCTAssertEqual(store.created.count, 1)
        XCTAssertEqual(store.commits, 1)
    }

    func testADiffWithoutItsErrorsFailsLoud() throws {
        var diff = Self.diff()
        diff.removeValue(forKey: "errors")
        XCTAssertThrowsError(try sync([diff])) {
            guard case .reminderDiffUnreadable(_)? = $0 as? HelpyError else { return XCTFail(HelpyError.describe($0)) }
        }
    }

    /// The app opening and the Shortcut at once: the second sync waits for the first, then reads
    /// the list it left. The list's first read waits for a second one (`SharedReminderList`), so
    /// syncs that were not queued would both read the ticked reminder and the missing one.
    func testTwoOverlappingSyncsCompleteATickedTaskOnceAndCreateEachReminderOnce() async throws {
        let (vault, root) = try Fixtures.reminderVault(diffsByList: [
            "ticked": Self.diff(creates: [Self.wanted()], completions: [["uuid": "abc", "path": Self.path]]),
            "ticked,created-1": Self.diff(),
        ], [Self.path: Self.task])
        let list = SharedReminderList([ListedReminder(id: "ticked", notes: Self.key, isCompleted: true)])
        let queue = ReminderSyncQueue()
        let sync: @Sendable () throws -> ReminderSyncOutcome = {
            try ReminderSync(store: list, vault: vault, calendar: Fixtures.calendar).run(.appOpened)
        }
        async let first = queue.run(sync)
        async let second = queue.run(sync)
        let outcomes = try await [first, second]
        XCTAssertEqual(outcomes.map(\.completedTasks).reduce(0, +), 1)
        XCTAssertEqual(list.created.count, 1)
        XCTAssertTrue(try String(contentsOf: root.appendingPathComponent(Self.path), encoding: .utf8).contains("\nstatus: done\n"))
    }

    func testTheListReachesHelpysDiffAsThePhonesWithEachTickABoolean() throws {
        let listed = [ListedReminder(id: "r1", notes: Self.key, isCompleted: true), ListedReminder(id: "hers", notes: nil, isCompleted: false)]
        let (_, _, root) = try sync([Self.diff()], listed: listed)
        let reminders = [Seen.Reminder(id: "r1", notes: Self.key, isCompleted: true), Seen.Reminder(id: "hers", notes: nil, isCompleted: false)]
        XCTAssertEqual(try seen(root), [Seen(reminders: reminders, writer: "phone", seenUuids: [])])
    }

    func testSeenTaskUuidsPersistAcrossSyncs() throws {
        let (vault, root) = try Fixtures.reminderVault(diffs: [
            Self.diff(seenUuids: ["abc", "def"]),
            Self.diff(seenUuids: ["abc", "def"]),
        ], [Self.path: Self.task])
        let store = FakeReminderStore([])
        _ = try ReminderSync(store: store, vault: vault, calendar: Fixtures.calendar).run(.appOpened)
        _ = try ReminderSync(store: store, vault: vault, calendar: Fixtures.calendar).run(.appOpened)
        XCTAssertEqual(try seen(root).map(\.seenUuids), [[], ["abc", "def"]])
    }

    func testAMomentHelpyCannotHaveMeantFailsBeforeAnythingIsWritten() throws {
        let diff = Self.diff(creates: [Self.wanted(), Self.wanted(alarms: ["demain"])], removals: [["id": "r1", "uuid": "abc", "slot": "normal"]])
        let (vault, _) = try Fixtures.reminderVault(diffs: [diff], [Self.path: Self.task])
        let store = FakeReminderStore([])
        XCTAssertThrowsError(try ReminderSync(store: store, vault: vault, calendar: Fixtures.calendar).run(.shortcut)) {
            XCTAssertEqual($0 as? HelpyError, .reminderMomentUnreadable("demain"))
        }
        XCTAssertEqual(store.removed, [])
        XCTAssertEqual(store.commits, 0)
    }

    func testABundleSyncHasNotUpdatedYetFailsNamingTheMissingBridge() throws {
        let (vault, root) = try Fixtures.reminderVault(diffs: [], [Self.path: Self.task])
        try "var HelpyIOSBridge = {};".write(to: root.appendingPathComponent(Fixtures.bridgePath), atomically: true, encoding: .utf8)
        XCTAssertThrowsError(try ReminderSync(store: FakeReminderStore([]), vault: vault, calendar: Fixtures.calendar).run(.shortcut)) {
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
    let seenUuids: [String]
}

/// The « Helpy » list in memory: what `ReminderSync` wrote, in order.
final class FakeReminderStore: ReminderStore {
    struct Update: Equatable {
        let id: String
        let content: ReminderContent
    }

    struct Restamp: Equatable {
        let id: String
        let notes: String
    }

    let listed: [ListedReminder]
    /// The listed reminders she deletes between the read and the writes.
    let vanished: Set<String>
    private(set) var created: [ReminderContent] = []
    private(set) var updated: [Update] = []
    private(set) var restamped: [Restamp] = []
    private(set) var removed: [String] = []
    private(set) var commits = 0

    init(_ listed: [ListedReminder], vanished: Set<String> = []) {
        self.listed = listed
        self.vanished = vanished
    }

    func reminders() throws -> [ListedReminder] { listed }
    func create(_ content: ReminderContent) throws { created.append(content) }
    func update(_ id: String, to content: ReminderContent) throws { updated.append(Update(id: id, content: content)) }

    func restamp(_ id: String, notes: String) throws {
        guard !vanished.contains(id) else { throw HelpyError.reminderMissing(id) }
        restamped.append(Restamp(id: id, notes: notes))
    }

    func remove(_ id: String) throws { removed.append(id) }
    func commit() throws { commits += 1 }
}

/// The « Helpy » list two syncs share, as EventKit's database is: a reminder is listed as soon as
/// it is created, under `created-<n>`. Its first read waits up to half a second for a second one,
/// so two syncs that are not queued both read the list before either writes.
final class SharedReminderList: ReminderStore, @unchecked Sendable {
    private let lock = NSLock()
    private let secondRead = DispatchSemaphore(value: 0)
    private var reads = 0
    private var listed: [ListedReminder]
    private var createdContents: [ReminderContent] = []

    init(_ listed: [ListedReminder]) {
        self.listed = listed
    }

    var created: [ReminderContent] { lock.withLock { createdContents } }

    func reminders() throws -> [ListedReminder] {
        let read = lock.withLock { () -> Int in
            reads += 1
            return reads
        }
        if read == 1 { _ = secondRead.wait(timeout: .now() + .milliseconds(500)) }
        if read == 2 { secondRead.signal() }
        return lock.withLock { listed }
    }

    func create(_ content: ReminderContent) throws {
        lock.withLock {
            createdContents.append(content)
            listed.append(ListedReminder(id: "created-\(createdContents.count)", notes: content.notes, isCompleted: false))
        }
    }

    func update(_ id: String, to content: ReminderContent) throws { XCTFail("no update expected, got \(id)") }
    func restamp(_ id: String, notes: String) throws { XCTFail("no restamp expected, got \(id)") }
    func remove(_ id: String) throws { XCTFail("no removal expected, got \(id)") }
    func commit() throws {}
}
