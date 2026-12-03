import SwiftUI
import UIKit
import XCTest

/// What the large tile works out from Helpy's day before drawing it: the window of its timeline,
/// the card of the tasks after it, its missed tasks, an event's hours, how its sections fold, a
/// « Continuer » deadline, and the link a title opens.
final class AgendaTileTests: XCTestCase {
    func at(_ hour: Int, _ minute: Int) -> Date {
        Calendar.current.date(bySettingHour: hour, minute: minute, second: 0, of: Date())!
    }

    /// A ten-minute task, drawn as Helpy's 25, missed from `lateAt` when Helpy says so.
    func task(_ name: String, at minute: Int, lateAt: Int? = nil) -> AgendaBlock {
        AgendaBlock(item: .task(TileTask(name: name, path: "Tâches/\(name).md", level: 2)), start: minute, end: minute + 25,
                    labelStart: minute, labelEnd: minute + 10, column: 0, columnCount: 1, lateAt: lateAt)
    }

    func event(at minute: Int) -> AgendaBlock {
        AgendaBlock(item: .event(path: "Calendrier/Concert.md", name: "Concert", colour: .blue), start: minute, end: minute + 60,
                    labelStart: minute, labelEnd: minute + 60, column: 0, columnCount: 1, lateAt: nil)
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

    /// The tile compares Helpy's `lateAt` with the clock: missed from that minute, never before,
    /// never without one (a done or `doing` task, an event).
    func testATaskIsMissedFromHelpysMinuteOn() {
        let call = task("Appeler", at: 9 * 60, lateAt: 9 * 60 + 15)
        XCTAssertNil(call.missed(at: 9 * 60 + 14))
        XCTAssertEqual(call.missed(at: 9 * 60 + 15)?.startText, "9:00")
        XCTAssertNil(task("Lire", at: 9 * 60).missed(at: 23 * 60))
        XCTAssertNil(event(at: 9 * 60).missed(at: 23 * 60))
    }

    /// 14:00, so the window starts at 13:00: the missed tasks that ended before it gather oldest
    /// first; one inside it, or not missed, stays out.
    /// Her « Chercher colis » at 15:00, missed, at 16:32: one missed row, and no card of it at
    /// the timeline's top edge as well (2026-12-03).
    func testAMissedRowIsNotDrawnInTheTimelineToo() {
        let window = TimelineWindow(now: at(16, 32))
        let colis = task("Chercher colis", at: 15 * 60, lateAt: 15 * 60)
        XCTAssertEqual(MissedTasks(blocks: [colis], before: window).shown.map(\.task.name), ["Chercher colis"])
        XCTAssertFalse(window.shows(colis))
        XCTAssertTrue(window.shows(task("Lessive", at: 16 * 60)))
        XCTAssertFalse(window.shows(task("Dîner", at: window.endMinute)))
    }

    func testMissedTasksBeforeTheWindowGatherOldestFirst() {
        let window = TimelineWindow(now: at(14, 0))
        let blocks = [task("Ranger", at: 10 * 60, lateAt: 10 * 60), task("Lire", at: 8 * 60), task("Appeler", at: 9 * 60, lateAt: 9 * 60),
                      task("Écrire", at: 13 * 60 + 30, lateAt: 13 * 60 + 30)]
        let missed = MissedTasks(blocks: blocks, before: window)
        XCTAssertEqual(missed.shown.map(\.task.name), ["Appeler", "Ranger"])
        XCTAssertEqual(missed.hidden, 0)
    }

    func testPastThreeMissedTasksTheLastRowCountsTheRest() {
        let window = TimelineWindow(now: at(18, 0))
        let blocks = (8...12).map { task("Tâche \($0)", at: $0 * 60, lateAt: $0 * 60) }
        let missed = MissedTasks(blocks: blocks, before: window)
        XCTAssertEqual(missed.shown.map(\.startText), ["8:00", "9:00"])
        XCTAssertEqual(missed.hidden, 3)
        XCTAssertEqual(MissedTasks(blocks: Array(blocks.prefix(3)), before: window).shown.count, 3)
    }

    /// Each section takes what the one above leaves; once one does not fit, « N de plus » counts
    /// every row left out.
    func testTheSectionsFoldInOrderWithRoomForTheRest() {
        let fold = ListFold(counts: [2, 4, 3], height: 300)
        XCTAssertEqual(fold.shown, [2, 3, 0])
        XCTAssertEqual(fold.hidden, 4)
        XCTAssertFalse(fold.isFirstShown(1))
        let room = ListFold.firstCaption + 2 * ListFold.row + ListFold.laterCaption + ListFold.row
        XCTAssertEqual(ListFold(counts: [0, 2, 1], height: room).shown, [0, 2, 1])
        XCTAssertTrue(ListFold(counts: [0, 2, 1], height: room).isFirstShown(1))
        XCTAssertEqual(ListFold(counts: [0, 0, 0], height: 300).hidden, 0)
    }

    /// Her « Continuer » row's pill takes the tier Helpy names; one the app does not mirror fails loud.
    func testAContinuingTasksPillTakesHelpysTier() throws {
        XCTAssertEqual(UIColor(try Palette.Pill.tone(named: "cool").to), UIColor(Palette.Pill.cool.to))
        XCTAssertThrowsError(try Palette.Pill.tone(named: "warm"))
    }

    func testAnEventShowsTheHoursItSpansNotItsDrawnBlock() {
        let dentist = AgendaBlock(item: .event(path: "Calendrier/Dentiste.md", name: "Dentiste", colour: .blue), start: 15 * 60, end: 15 * 60 + 25,
                                  labelStart: 15 * 60, labelEnd: 15 * 60 + 10, column: 0, columnCount: 1, lateAt: nil)
        XCTAssertEqual(dentist.rangeText, "15:00 – 15:10")
    }

    /// A `helpy://` link would open the Helpy app first, then Obsidian.
    func testATitleOpensObsidianItself() {
        XCTAssertEqual(TileTask(name: "Écrire", path: "Tâches/6c1504e3.md", level: 2).link.absoluteString, "obsidian://helpy-open-task?uuid=6c1504e3")
    }
}
