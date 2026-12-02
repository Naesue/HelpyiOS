import XCTest
@testable import HelpyCore

final class HabitVaultTests: XCTestCase {
    let today = Fixtures.date(2026, 12, 2, 23, 30)
    let todayPath = "Journal/2026/12-décembre/02-12-2026.md"
    let mondayPath = "Journal/2026/11-novembre/30-11-2026.md"
    let yesterdayPath = "Journal/2026/12-décembre/01-12-2026.md"

    func testProgressCountsTodayForDailyAndTheWeekForWeekly() throws {
        let (vault, _) = try Fixtures.vault(notes: [
            todayPath: Fixtures.note(habits: ["reading: 1", "stretch: 1"]),
            mondayPath: Fixtures.note(habits: ["reading: 2", "stretch: 1"]),
        ])
        let done = try vault.progress(at: today).map(\.done)
        XCTAssertEqual(done, [1, 2, 0])
    }

    func testLateDayStartReadsYesterdaysNoteBeforeItsHour() throws {
        let (vault, _) = try Fixtures.vault(notes: [
            yesterdayPath: Fixtures.note(habits: ["cards: 1"]),
            todayPath: Fixtures.note(habits: []),
        ])
        let early = try vault.progress(at: Fixtures.date(2026, 12, 2, 2, 0))
        XCTAssertEqual(early.first { $0.id == "cards" }?.done, 1)
    }

    func testBumpWritesTheNextValueAndWrapsAtTheGoal() throws {
        let (vault, root) = try Fixtures.vault(notes: [todayPath: Fixtures.note(habits: ["reading: 2"])])
        XCTAssertEqual(try vault.bump("reading", at: today), 0)
        XCTAssertEqual(try vault.bump("reading", at: today), 1)
        let text = try String(contentsOf: root.appendingPathComponent(todayPath), encoding: .utf8)
        XCTAssertEqual(text, Fixtures.note(habits: ["reading: 1"]))
    }

    func testBumpTogglesAWeeklyHabitForToday() throws {
        let (vault, _) = try Fixtures.vault(notes: [todayPath: Fixtures.note(habits: [])])
        XCTAssertEqual(try vault.bump("stretch", at: today), 1)
        XCTAssertEqual(try vault.bump("stretch", at: today), 0)
    }

    func testBumpRefusesAutomaticUnknownAndMissingNote() throws {
        let (vault, _) = try Fixtures.vault(notes: [:])
        XCTAssertThrowsError(try vault.bump("cards", at: today)) { XCTAssertEqual($0 as? HelpyError, .automaticHabit("cards")) }
        XCTAssertThrowsError(try vault.bump("yoga", at: today)) { XCTAssertEqual($0 as? HelpyError, .unknownHabit("yoga")) }
        XCTAssertThrowsError(try vault.bump("reading", at: today)) { XCTAssertEqual($0 as? HelpyError, .dailyNoteMissing(todayPath)) }
    }

    func testUnknownSidecarSchemaFailsLoud() throws {
        let (_, root) = try Fixtures.vault(notes: [:])
        try #"{"schema": 3, "habits": {"definitions": []}}"#.write(
            to: root.appendingPathComponent(HabitVault.sidecarPath), atomically: true, encoding: .utf8)
        XCTAssertThrowsError(try HabitVault(root: root, calendar: Fixtures.calendar).definitions()) {
            XCTAssertEqual($0 as? HelpyError, .unsupportedSidecarSchema(3))
        }
    }

    func testAppBundleIDIsRecoveredFromTheWidgets() {
        XCTAssertEqual(SharedContainer.appBundleID(from: "io.example.habits.TEAM.widgets"), "io.example.habits.TEAM")
        XCTAssertEqual(SharedContainer.appBundleID(from: "io.example.habits.TEAM"), "io.example.habits.TEAM")
    }
}
