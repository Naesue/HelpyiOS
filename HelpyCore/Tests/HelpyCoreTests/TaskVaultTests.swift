import XCTest
@testable import HelpyCore

/// Her day read from the index Helpy published (`Fixtures.index`). Where each item goes and in
/// which order is Helpy's rule, tested in Helpy: these tests check the reader keeps it.
final class TaskVaultTests: XCTestCase {
    let write = DayTask(path: "Tâches/write.md", name: "Écrire", importance: 3, status: "doing")
    let call = DayTask(path: "Tâches/call.md", name: "Appeler", importance: 2, status: "todo")
    let file = DayTask(path: "Tâches/file.md", name: "Classer", importance: nil, status: "todo")
    let late = DayTask(path: "Tâches/late.md", name: "Rendre", importance: 4, status: "todo")
    let dentist = DayEvent(path: "Calendrier/dentiste.md", name: "Dentiste", calendarColor: "#039be5")

    func readDay(_ index: String = Fixtures.index()) throws -> HelpyDay {
        try Fixtures.taskVault(index).day()
    }

    func testEveryListKeepsHelpysOrder() throws {
        let day = try readDay()
        XCTAssertEqual(day.next, [
            NextTask(task: file, start: nil, daysLate: nil),
            NextTask(task: late, start: nil, daysLate: 2),
            NextTask(task: call, start: 570, daysLate: nil),
        ])
        XCTAssertEqual(day.timeline, [
            TimelineBlock(item: .event(dentist), start: 540, end: 600, labelStart: 540, labelEnd: 600, column: 0, columnCount: 2),
            TimelineBlock(item: .task(call), start: 570, end: 595, labelStart: 570, labelEnd: 580, column: 1, columnCount: 2),
        ])
        XCTAssertEqual(day.noHour, [.due(file), .task(write)])
        XCTAssertEqual(day.late, [LateTask(task: late, daysLate: 2)])
        XCTAssertEqual(day.running.map(\.task.path), ["Tâches/write.md", "Tâches/read.md"])
    }

    func testARunningTaskCarriesItsChronoWhateverFormItsStartHas() throws {
        let day = try readDay()
        XCTAssertEqual(day.today, "2026-12-03")
        XCTAssertEqual(day.refreshedAt.timeIntervalSince1970, 1_796_290_386.478, accuracy: 0.001)
        XCTAssertEqual(day.running.first, RunningTask(task: write, openStart: Date(timeIntervalSince1970: 1_796_290_174), closedTotalMs: 1_200_000))
        XCTAssertEqual(day.running.last?.openStart, Date(timeIntervalSince1970: 1_796_288_446))
    }

    func testADayFromAnotherDateStillDecodes() throws {
        XCTAssertEqual(try readDay(Fixtures.index(today: "2026-12-02")).today, "2026-12-02")
    }

    func testADayNotPublishedYetFailsLoud() {
        XCTAssertThrowsError(try readDay(Fixtures.index(day: nil))) { XCTAssertEqual($0 as? HelpyError, .dayNotPublished) }
    }

    func testAPathWithNoRowFailsLoud() {
        let tasks = Fixtures.dayTasks.filter { $0["path"] as? String != "Tâches/late.md" }
        XCTAssertThrowsError(try readDay(Fixtures.index(tasks: tasks))) { XCTAssertEqual($0 as? HelpyError, .dayRowMissing("Tâches/late.md")) }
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

    func testUnknownSchemaFailsLoudBeforeTheShapeIsRead() {
        XCTAssertThrowsError(try readDay(#"{"schema": 3}"#)) { XCTAssertEqual($0 as? HelpyError, .unsupportedSidecarSchema(3)) }
    }
}
