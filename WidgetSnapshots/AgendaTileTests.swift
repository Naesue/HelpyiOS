import SwiftUI
import XCTest

/// What the large tile works out from Helpy's day before drawing it: the window of its timeline,
/// the card of the tasks after it, an event's hours, and the link a title opens.
final class AgendaTileTests: XCTestCase {
    func at(_ hour: Int, _ minute: Int) -> Date {
        Calendar.current.date(bySettingHour: hour, minute: minute, second: 0, of: Date())!
    }

    /// A ten-minute task, drawn as Helpy's 25.
    func task(_ name: String, at minute: Int) -> AgendaBlock {
        AgendaBlock(item: .task(TileTask(name: name, path: "Tâches/\(name).md", level: 2)), start: minute, end: minute + 25,
                    labelStart: minute, labelEnd: minute + 10, column: 0, columnCount: 1)
    }

    func event(at minute: Int) -> AgendaBlock {
        AgendaBlock(item: .event(name: "Concert", colour: .blue), start: minute, end: minute + 60, labelStart: minute, labelEnd: minute + 60,
                    column: 0, columnCount: 1)
    }

    /// She wants the hour before now, never two (2026-12-03).
    func testTheWindowStartsAtMostAnHourBeforeNowWithItsLinesOnWholeHours() {
        for minute in 0..<(24 * 60) {
            let window = TimelineWindow(now: at(minute / 60, minute % 60))
            XCTAssertTrue((0...60).contains(window.nowMinutes - window.firstMinute), "at \(window.nowMinutes): from \(window.firstMinute)")
            XCTAssertTrue(window.hours.allSatisfy { (window.firstMinute...window.endMinute).contains($0 * 60) }, "at \(window.nowMinutes)")
        }
        let window = TimelineWindow(now: at(16, 59))
        XCTAssertEqual(window.firstMinute, 15 * 60 + 59)
        XCTAssertEqual(window.hours, Array(16...21))
    }

    func testOnlyTimedTasksAfterTheWindowAreCountedFromTheEarliest() {
        let window = TimelineWindow(now: at(16, 0))
        let blocks = [task("Appeler", at: 16 * 60 + 30), event(at: 21 * 60 + 15), task("Arroser", at: 22 * 60), task("Lire", at: 21 * 60 + 30)]
        let later = LaterTasks(blocks: blocks, after: window)
        XCTAssertEqual(later?.count, 2)
        XCTAssertEqual(later?.text, "+2 tâches dès 21h30")
        XCTAssertEqual(LaterTasks(blocks: [task("Arroser", at: 22 * 60)], after: window)?.text, "+1 tâche à 22h")
        XCTAssertNil(LaterTasks(blocks: [task("Appeler", at: 16 * 60 + 30), event(at: 22 * 60)], after: window))
    }

    func testAnEventShowsTheHoursItSpansNotItsDrawnBlock() {
        let dentist = AgendaBlock(item: .event(name: "Dentiste", colour: .blue), start: 15 * 60, end: 15 * 60 + 25,
                                  labelStart: 15 * 60, labelEnd: 15 * 60 + 10, column: 0, columnCount: 1)
        XCTAssertEqual(dentist.rangeText, "15:00 – 15:10")
    }

    /// A `helpy://` link would open the Helpy app first, then Obsidian.
    func testATitleOpensObsidianItself() {
        XCTAssertEqual(TileTask(name: "Écrire", path: "Tâches/6c1504e3.md", level: 2).link.absoluteString, "obsidian://helpy-open-task?uuid=6c1504e3")
    }
}
