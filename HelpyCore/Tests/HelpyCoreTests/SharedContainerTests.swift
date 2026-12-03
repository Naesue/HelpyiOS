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

    /// « Autre tâche » runs none of Helpy's actions, so the banner of a tap that failed stays.
    func testAutreTacheLeavesTheFailureOfATap() throws {
        let container = try container()
        try container.recordTaskTap(of: "Écrire") { throw HelpyError.indexNotRewritten }
        try container.showNextSuggestion(in: try day())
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
