import XCTest
@testable import HelpyCore

final class SharedContainerTests: XCTestCase {
    func container() throws -> SharedContainer {
        SharedContainer(url: try Fixtures.cacheFolder())
    }

    /// Her day on `today`; `next` keeps only those of `Fixtures.day`'s paths.
    func day(_ today: String = "2026-12-03", next paths: [String]? = nil) throws -> HelpyDay {
        let next = (Fixtures.day["next"] as! [[String: Any]]).filter { paths?.contains($0["path"] as! String) ?? true }
        return try Fixtures.taskVault(Fixtures.index(today: today, day: Fixtures.dayReplacing("next", with: next))).day()
    }

    func testTheListOpensPagesAndClosesOnTheTaskSheTouched() throws {
        let container = try container()
        let day = try day()
        XCTAssertEqual(try container.taskPick(for: day), TaskPick(day))
        try container.changeTaskPick(for: day) { $0.listing(page: 1) }
        XCTAssertEqual(try container.taskPick(for: day).page, 1)
        try container.changeTaskPick(for: day) { $0.picking("Tâches/call.md") }
        XCTAssertEqual(try container.taskPick(for: day).path, "Tâches/call.md")
        XCTAssertNil(try container.taskPick(for: day).page)
        try container.changeTaskPick(for: day) { $0.listing(page: 0).closingList }
        XCTAssertEqual(try container.taskPick(for: day).path, "Tâches/call.md", "✕ keeps her pick")
    }

    func testAPickThatLeftNextIsDroppedForGood() throws {
        let container = try container()
        try container.changeTaskPick(for: try day()) { $0.picking("Tâches/call.md") }
        XCTAssertNil(try container.taskPick(for: try day(next: ["Tâches/file.md"])).path)
        XCTAssertNil(try container.taskPick(for: try day()).path, "back in next, it is no longer her pick")
    }

    func testAnotherDayForgetsThePickAndTheList() throws {
        let container = try container()
        try container.changeTaskPick(for: try day()) { $0.picking("Tâches/call.md").listing(page: 2) }
        let tomorrow = try day("2026-12-04")
        XCTAssertEqual(try container.taskPick(for: tomorrow), TaskPick(tomorrow))
    }

    /// Picking runs none of Helpy's actions, so the banner of a tap that failed stays.
    func testPickingLeavesTheFailureOfATap() throws {
        let container = try container()
        try container.recordTaskTap(of: "Écrire") { throw HelpyError.indexNotRewritten }
        try container.changeTaskPick(for: try day()) { $0.picking("Tâches/call.md") }
        XCTAssertEqual(try container.lastTaskTapFailure(), "« Écrire » : \(HelpyError.indexNotRewritten.message)")
    }

    func testATaskFailureIsKeptApartFromHabitTaps() throws {
        let container = try container()
        try container.recordTaskTap(of: "Écrire") { throw HelpyError.indexNotRewritten }
        try container.recordTap(of: "reading") {}
        XCTAssertEqual(try container.lastTaskTapFailure(), "« Écrire » : \(HelpyError.indexNotRewritten.message)")
        try container.recordTaskTap(of: "Écrire") {}
        XCTAssertNil(try container.lastTaskTapFailure())
    }
}
