import XCTest
@testable import HelpyCore

final class SharedContainerTests: XCTestCase {
    func container() throws -> SharedContainer {
        SharedContainer(url: try Fixtures.cacheFolder())
    }

    func day(_ today: String = "2026-12-03") throws -> HelpyDay {
        try Fixtures.taskVault(Fixtures.index(today: today)).day()
    }

    func testAutreTacheWalksHelpysListAndComesBackToTheFirst() throws {
        let container = try container()
        let day = try day()
        XCTAssertEqual(try container.suggestionIndex(for: day), 0)
        var shown: [Int] = []
        for _ in day.next {
            try container.showNextSuggestion(in: day)
            shown.append(try container.suggestionIndex(for: day))
        }
        XCTAssertEqual(shown, [1, 2, 0])
    }

    func testAnotherDayStartsAgainAtTheFirst() throws {
        let container = try container()
        try container.showNextSuggestion(in: try day())
        XCTAssertEqual(try container.suggestionIndex(for: try day("2026-12-04")), 0)
    }

    func testAFinishedTaskIsHandedOutOnceWhileFresh() throws {
        let container = try container()
        let (vault, _) = try Fixtures.taskBridgeVault(["Tâches/a.md": "---\ntype: task\nstatus: todo\n---\n"])
        let finished = try vault.finish("Tâches/a.md")
        try container.rememberFinished(finished)
        XCTAssertEqual(try container.takeFinishedTask(at: finished.at.addingTimeInterval(2), freshFor: 10), finished)
        XCTAssertNil(try container.takeFinishedTask(at: finished.at.addingTimeInterval(2), freshFor: 10))
        try container.rememberFinished(finished)
        XCTAssertNil(try container.takeFinishedTask(at: finished.at.addingTimeInterval(11), freshFor: 10))
        XCTAssertFalse(FileManager.default.fileExists(atPath: container.finishedTaskURL.path))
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
