import XCTest
@testable import HelpyCore

final class HabitRulesTests: XCTestCase {
    func testDailyCounterIncrementsThenWrapsAtGoal() {
        XCTAssertEqual(HabitRules.nextValue(0, goal: 2), 1)
        XCTAssertEqual(HabitRules.nextValue(1, goal: 2), 2)
        XCTAssertEqual(HabitRules.nextValue(2, goal: 2), 0)
        XCTAssertEqual(HabitRules.nextValue(1, goal: 1), 0)
        XCTAssertEqual(HabitRules.nextValue(5, goal: 2), 0)
    }

    func testWeeklyHabitTogglesTheDayWhateverItsGoal() throws {
        let weekly = try Fixtures.definition(#"{"name": "stretch", "icon": "🧘", "count": 3, "frequency": "weekly"}"#)
        XCTAssertEqual(try HabitRules.nextDailyValue(for: weekly, current: 0), 1)
        XCTAssertEqual(try HabitRules.nextDailyValue(for: weekly, current: 1), 0)
    }

    func testMissingFrequencyMeansDailyAndUnknownOneFailsLoud() throws {
        let plain = try Fixtures.definition(#"{"name": "a", "icon": "x", "count": 2}"#)
        XCTAssertEqual(try plain.frequency(), .daily)
        let odd = try Fixtures.definition(#"{"name": "a", "icon": "x", "count": 2, "frequency": "monthly"}"#)
        XCTAssertThrowsError(try odd.frequency()) { XCTAssertEqual($0 as? HelpyError, .unknownFrequency("monthly")) }
    }

    func testLateDayStartCreditsEarlyHoursToThePreviousDay() throws {
        let cards = try Fixtures.definition(#"{"name": "cards", "icon": "🃏", "count": 1, "day_start_hour": 4}"#)
        let before = try HabitRules.effectiveDate(for: cards, at: Fixtures.date(2026, 7, 22, 3, 59))
        let after = try HabitRules.effectiveDate(for: cards, at: Fixtures.date(2026, 7, 22, 4, 0))
        XCTAssertEqual(Fixtures.calendar.component(.day, from: before), 21)
        XCTAssertEqual(Fixtures.calendar.component(.day, from: after), 22)
    }

    func testInvalidDayStartHourFailsLoud() throws {
        let broken = try Fixtures.definition(#"{"name": "a", "icon": "x", "count": 1, "day_start_hour": 24}"#)
        XCTAssertThrowsError(try HabitRules.effectiveDate(for: broken, at: Date())) {
            XCTAssertEqual($0 as? HelpyError, .invalidDayStartHour(24))
        }
    }

    func testDisplayNameSpacesAndCapitalizes() throws {
        let walk = try Fixtures.definition(#"{"name": "morning_walk", "icon": "🚶", "count": 1}"#)
        XCTAssertEqual(HabitProgress(definition: walk, done: 0).displayName, "Morning walk")
    }
}
