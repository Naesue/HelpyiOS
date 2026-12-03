import XCTest
@testable import HelpyCore

/// Her day read from the index Helpy published (`Fixtures.index`). Where each item goes, in
/// which order and with which importance is Helpy's rule, tested in Helpy: these tests check the
/// reader keeps it.
final class TaskVaultTests: XCTestCase {
    let write = DayTask(path: "Tâches/write.md", name: "Écrire", importance: 2, status: "doing")
    let call = DayTask(path: "Tâches/call.md", name: "Appeler", importance: 0, status: "todo")
    /// Her note has no `importance`: the level is the one Helpy published.
    let file = DayTask(path: "Tâches/file.md", name: "Classer", importance: 1, status: "todo")
    let late = DayTask(path: "Tâches/late.md", name: "Rendre", importance: 4, status: "todo")
    let span = DayTask(path: "Tâches/span.md", name: "Trier", importance: 3, status: "todo")
    let dentist = DayEvent(path: "Calendrier/dentiste.md", name: "Dentiste", calendarColor: "#039be5")

    func readDay(_ index: String = Fixtures.index()) throws -> HelpyDay {
        try Fixtures.taskVault(index).day()
    }

    func testEveryListKeepsHelpysOrderAndEachTaskHelpysImportance() throws {
        let day = try readDay()
        XCTAssertEqual(day.next, [
            NextTask(task: file, start: nil, daysLate: nil, section: .today, lateBlock: nil, pills: []),
            NextTask(task: late, start: nil, daysLate: 2, section: .late, lateBlock: "2–3 jours", pills: []),
            NextTask(task: span, start: nil, daysLate: nil, section: .continuing, lateBlock: nil,
                     pills: [RowPill(icon: "deskclock.fill", label: "3 jours", tier: "fresh")]),
            NextTask(task: call, start: 570, daysLate: nil, section: nil, lateBlock: nil, pills: [RowPill(icon: "calendar", label: "09h30", tier: "fresh")]),
        ])
        XCTAssertEqual(day.timeline, [
            TimelineBlock(item: .event(dentist), start: 540, end: 600, labelStart: 540, labelEnd: 600, column: 0, columnCount: 2, lateAt: nil),
            TimelineBlock(item: .task(call), start: 570, end: 595, labelStart: 570, labelEnd: 580, column: 1, columnCount: 2, lateAt: 570),
        ])
        XCTAssertEqual(day.noHour, [.task(file), .task(write)])
        XCTAssertEqual(day.late, [LateTask(task: late, daysLate: 2)])
        XCTAssertEqual(day.continuing, [ContinuingTask(task: span, duringLabel: "3 jours", duringTier: "fresh")])
        XCTAssertEqual(day.running, ["Tâches/write.md", "Tâches/read.md"])
        XCTAssertEqual(day.enCours.map(\.task.path), ["Tâches/write.md", "Tâches/read.md", "Tâches/paint.md", "Tâches/wash.md"])
    }

    func testTheEnCoursBandCountsAnOpenChronoAndStandsStillOtherwise() throws {
        let day = try readDay()
        XCTAssertEqual(day.enCours.map(\.chrono), [
            .open(openStart: Date(timeIntervalSince1970: 1_796_290_174), closedTotalMs: 1_200_000),
            .open(openStart: Date(timeIntervalSince1970: 1_796_288_446), closedTotalMs: 0),
            .paused(workedMinutes: 65.5),
            .notStarted,
        ])
        XCTAssertEqual(day.enCours.first?.task, write)
    }

    func testADayFromAnotherDateStillDecodes() throws {
        XCTAssertEqual(try readDay(Fixtures.index(today: "2026-12-02")).today, "2026-12-02")
        XCTAssertEqual(try readDay().refreshedAt.timeIntervalSince1970, 1_796_290_386.478, accuracy: 0.001)
    }

    func testADayNotPublishedYetFailsLoud() {
        XCTAssertThrowsError(try readDay(Fixtures.index(day: nil))) { XCTAssertEqual($0 as? HelpyError, .dayNotPublished) }
    }

    func testAPathWithNoRowFailsLoud() {
        let tasks = Fixtures.dayTasks.filter { $0["path"] as? String != "Tâches/late.md" }
        XCTAssertThrowsError(try readDay(Fixtures.index(tasks: tasks))) { XCTAssertEqual($0 as? HelpyError, .dayRowMissing("Tâches/late.md")) }
    }

    func testATaskItemWithoutImportanceFailsLoud() {
        let day = Fixtures.dayReplacing("noHour", with: [["path": "Tâches/file.md", "kind": "task"]])
        XCTAssertThrowsError(try readDay(Fixtures.index(day: day))) { XCTAssertEqual($0 as? HelpyError, .dayImportanceMissing("Tâches/file.md")) }
    }

    /// Helpy no longer publishes `due` items: such a task sits where the Today view puts it.
    func testADueItemOfAnOlderHelpyFailsLoud() {
        let day = Fixtures.dayReplacing("noHour", with: [["path": "Tâches/file.md", "kind": "due", "importance": 1] as [String: Any]])
        XCTAssertThrowsError(try readDay(Fixtures.index(day: day))) { XCTAssertTrue($0 is DecodingError, "\($0)") }
    }

    func testARunningRowAppendedByAStatusPatchFailsLoud() {
        let tasks = Fixtures.dayTasks.map { row -> [String: Any] in
            row["path"] as? String == "Tâches/read.md" ? row.filter { !$0.key.hasPrefix("_") } : row
        }
        XCTAssertThrowsError(try readDay(Fixtures.index(tasks: tasks))) { XCTAssertEqual($0 as? HelpyError, .chronoNotComputed("Lire")) }
    }

    func testAnUnreadableChronoStartFailsLoud() {
        let tasks = Fixtures.dayTasks.map { row -> [String: Any] in
            row["path"] as? String == "Tâches/read.md" ? row.merging(["_openStart": "ce matin"]) { $1 } : row
        }
        XCTAssertThrowsError(try readDay(Fixtures.index(tasks: tasks))) {
            XCTAssertEqual($0 as? HelpyError, .indexDateUnreadable(field: "_openStart", value: "ce matin"))
        }
    }

    func testATaskRowWithANumericNameFailsLoud() {
        XCTAssertThrowsError(try readDay(Fixtures.index(tasks: Fixtures.dayTasks + [Fixtures.numericNameTask]))) {
            XCTAssertTrue($0 is DecodingError, "\($0)")
        }
    }

    /// 2026-12-03 on her iPhone: an index Helpy 4 wrote has no `duringLabel`, and the tile said only
    /// « keyNotFound ».
    func testADayFromAnOlderHelpyNamesTheVersionBeforeItsFields() {
        XCTAssertThrowsError(try readDay(Fixtures.index(writerVersion: 5))) {
            XCTAssertEqual($0 as? HelpyError, .dayWrittenByOlderHelpy(written: 5, needed: 6))
        }
    }

    func testUnknownSchemaFailsLoudBeforeTheShapeIsRead() {
        XCTAssertThrowsError(try readDay(#"{"schema": 3}"#)) { XCTAssertEqual($0 as? HelpyError, .unsupportedSidecarSchema(3)) }
    }
}
