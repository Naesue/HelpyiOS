import XCTest
@testable import HelpyCore

final class JournalLayoutTests: XCTestCase {
    func testParsesHelpyJournalConfig() throws {
        XCTAssertEqual(try JournalLayout.parse(configSource: Fixtures.journalConfig), Fixtures.layout)
    }

    func testConfigWithoutTwelveMonthsFailsLoud() {
        let source = #"JOURNAL_BASE: "Journal", MOIS_FR: ["janvier", "février"]"#
        XCTAssertThrowsError(try JournalLayout.parse(configSource: source)) {
            XCTAssertEqual($0 as? HelpyError, .journalConfigUnreadable("MOIS_FR a 2 mois"))
        }
    }

    func testDailyNotePathMatchesHelpy() {
        let path = Fixtures.layout.dailyNotePath(for: Fixtures.date(2026, 12, 2), calendar: Fixtures.calendar)
        XCTAssertEqual(path, "Journal/2026/12-décembre/02-12-2026.md")
    }

    func testSundayClosesAWeekThatStartedOnMonday() {
        let paths = Fixtures.layout.weekDailyPaths(containing: Fixtures.date(2026, 12, 6), calendar: Fixtures.calendar)
        XCTAssertEqual(paths.count, 7)
        XCTAssertEqual(paths.first, "Journal/2026/11-novembre/30-11-2026.md")
        XCTAssertEqual(paths.last, "Journal/2026/12-décembre/06-12-2026.md")
    }

    func testMondayOpensItsOwnWeek() {
        let paths = Fixtures.layout.weekDailyPaths(containing: Fixtures.date(2026, 12, 7), calendar: Fixtures.calendar)
        XCTAssertEqual(paths.first, "Journal/2026/12-décembre/07-12-2026.md")
    }
}
