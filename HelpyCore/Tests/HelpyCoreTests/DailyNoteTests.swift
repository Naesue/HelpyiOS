import XCTest
@testable import HelpyCore

final class DailyNoteTests: XCTestCase {
    let obsidianNote = """
    ---
    type: journal
    calendar:
      date: 2026-12-01
    habits:
      cards:
        version: 1
        reviewCount: 176
      reading: 1
    weather:
      tmax: 7
    ---
    Body text
    """

    func testReadsNumericCountsAndTreatsOthersAsZero() throws {
        let note = DailyNote(text: obsidianNote, path: "n.md")
        XCTAssertEqual(try note.count(of: "reading"), 1)
        XCTAssertEqual(try note.count(of: "cards"), 0)
        XCTAssertEqual(try note.count(of: "absent"), 0)
    }

    func testReplacingACountChangesOnlyThatLine() throws {
        var note = DailyNote(text: obsidianNote, path: "n.md")
        try note.setCount(2, of: "reading")
        XCTAssertEqual(note.text, obsidianNote.replacingOccurrences(of: "  reading: 1", with: "  reading: 2"))
    }

    func testNewHabitGoesAfterTheWholeBlockNestedLinesIncluded() throws {
        var note = DailyNote(text: obsidianNote, path: "n.md")
        try note.setCount(1, of: "stretch")
        XCTAssertEqual(note.text, obsidianNote.replacingOccurrences(of: "  reading: 1\n", with: "  reading: 1\n  stretch: 1\n"))
        XCTAssertEqual(try note.count(of: "stretch"), 1)
    }

    func testCreatesTheBlockWhenTheNoteHasNone() throws {
        var note = DailyNote(text: "---\ntype: journal\n---\nBody", path: "n.md")
        try note.setCount(1, of: "reading")
        XCTAssertEqual(note.text, "---\ntype: journal\nhabits:\n  reading: 1\n---\nBody")
    }

    func testExpandsAnEmptyFlowMap() throws {
        var note = DailyNote(text: "---\nhabits: {}\nmood: 5\n---\n", path: "n.md")
        try note.setCount(1, of: "reading")
        XCTAssertEqual(note.text, "---\nhabits:\n  reading: 1\nmood: 5\n---\n")
    }

    func testNeverOverwritesANonNumericEntry() {
        var note = DailyNote(text: obsidianNote, path: "n.md")
        XCTAssertThrowsError(try note.countBeforeBump(of: "cards")) { XCTAssertEqual($0 as? HelpyError, .nonNumericHabit("cards")) }
        XCTAssertThrowsError(try note.setCount(1, of: "cards")) { XCTAssertEqual($0 as? HelpyError, .nonNumericHabit("cards")) }
    }

    func testNoteWithoutFrontmatterFailsLoud() {
        let note = DailyNote(text: "Just text", path: "n.md")
        XCTAssertThrowsError(try note.count(of: "reading")) { XCTAssertEqual($0 as? HelpyError, .missingFrontmatter("n.md")) }
    }

    func testInlineFlowMapWithEntriesIsRefused() {
        let note = DailyNote(text: "---\nhabits: {reading: 1}\n---\n", path: "n.md")
        XCTAssertThrowsError(try note.count(of: "reading")) {
            XCTAssertEqual($0 as? HelpyError, .unsupportedHabitsBlock("habits: {reading: 1}"))
        }
    }
}
