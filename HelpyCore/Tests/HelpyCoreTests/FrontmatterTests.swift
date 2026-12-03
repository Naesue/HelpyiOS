import XCTest
@testable import HelpyCore

final class FrontmatterTests: XCTestCase {
    let taskNote = """
    ---
    name: "feat(core): Give Helpy's Obsidian calls an iPhone side"
    status: todo
    importance: 2
    project: '[[HelpyiOS]]'
    agentWrites:
      - HelpyCore/Sources/HelpyCore/ObsidianApp.swift
      - HelpyCore/Sources/HelpyCore/VaultHost.swift
    calendar:
      date: 2026-12-03
    summary: |
      Two lines
      of text
    tags: [dev, ios]
    reminders:
      - type: relative
        offset: PT0M
    steps:
      - - nested
    notes:
      - a line
        that goes on
    claudeStartedAt: 2026-12-03T10:00:00+01:00
    ---
    ## Objectif

    status: todo stays in the body.
    """

    /// A recurring task laid out as Obsidian writes one in her vault, with a quoted instance and a
    /// bare-text one a hand edit leaves.
    let recurringNote = """
    ---
    name: Lessive
    status: todo
    recurrence_anchor: completion
    recurrence: FREQ=WEEKLY;BYDAY=MO
    scheduled: 2026-12-02T16:00
    complete_instances:
      - 2026-07-04
      - "2026-07-07"
    skipped_instances: 2026-04-27
    tags: []
    ---
    Body
    """

    func edited(_ edits: [Frontmatter.Edit], in text: String) throws -> String {
        var note = Frontmatter(text: text, path: "t.md")
        try note.apply(edits)
        return note.text
    }

    func edited(_ edits: [Frontmatter.Edit]) throws -> String {
        try edited(edits, in: taskNote)
    }

    func noteReplacing(_ old: String, with new: String) -> String {
        taskNote.replacingOccurrences(of: old, with: new)
    }

    func recurringReplacing(_ old: String, with new: String) -> String {
        recurringNote.replacingOccurrences(of: old, with: new)
    }

    func testReplacingAValueChangesOnlyItsLine() throws {
        XCTAssertEqual(try edited([.set("status", .text("doing"))]), noteReplacing("\nstatus: todo\n", with: "\nstatus: doing\n"))
    }

    func testANewKeyGoesJustBeforeTheClosingLine() throws {
        XCTAssertEqual(
            try edited([.set("completedDate", .text("2026-12-03"))]),
            noteReplacing("+01:00\n---\n", with: "+01:00\ncompletedDate: 2026-12-03\n---\n")
        )
    }

    func testRemovingAKeyDeletesOnlyItsLine() throws {
        XCTAssertEqual(try edited([.remove("claudeStartedAt")]), noteReplacing("claudeStartedAt: 2026-12-03T10:00:00+01:00\n", with: ""))
    }

    func testRemovingAnAbsentKeyChangesNothing() throws {
        XCTAssertEqual(try edited([.remove("blockedBy")]), taskNote)
    }

    func testAQuotedValueKeepsItsQuotes() throws {
        XCTAssertEqual(
            try edited([.set("name", .text("Done: \"here\"")), .set("project", .text("[[Helpy's]]"))]),
            noteReplacing(#"""
            name: "feat(core): Give Helpy's Obsidian calls an iPhone side"
            status: todo
            importance: 2
            project: '[[HelpyiOS]]'
            """#, with: #"""
            name: "Done: \"here\""
            status: todo
            importance: 2
            project: '[[Helpy''s]]'
            """#)
        )
    }

    func testAPlainValueIsQuotedOnlyWhenYAMLWouldReadItOtherwise() throws {
        let lines = [
            "doing": "status: doing",
            "2026-12-03T09:15:06.946Z": "status: 2026-12-03T09:15:06.946Z",
            "👩‍💻 dev": "status: 👩‍💻 dev",
            "[[HelpyiOS]]": #"status: "[[HelpyiOS]]""#,
            "0123": #"status: "0123""#,
            "1.5": #"status: "1.5""#,
            "true": #"status: "true""#,
            "No": #"status: "No""#,
            "12:30": #"status: "12:30""#,
            "a: b": #"status: "a: b""#,
            "a #b": #"status: "a #b""#,
            "": #"status: """#,
            "two\nlines": #"status: "two\nlines""#,
        ]
        for (text, line) in lines {
            XCTAssertEqual(try edited([.set("status", .text(text))]), noteReplacing("\nstatus: todo\n", with: "\n\(line)\n"), text)
        }
    }

    func testNumbersBooleansAndNullAreWrittenAsTheyCome() throws {
        XCTAssertEqual(try edited([.set("importance", .literal("3"))]), noteReplacing("importance: 2", with: "importance: 3"))
        XCTAssertEqual(try edited([.set("importance", .literal("false"))]), noteReplacing("importance: 2", with: "importance: false"))
        XCTAssertEqual(try edited([.set("status", .null)]), noteReplacing("\nstatus: todo\n", with: "\nstatus:\n"))
    }

    func testSeveralEditsKeepEveryOtherByte() throws {
        let edits: [Frontmatter.Edit] = [
            .set("status", .text("done")), .set("completedDate", .text("2026-12-03")), .remove("claudeStartedAt"),
        ]
        let expected = noteReplacing("\nstatus: todo\n", with: "\nstatus: done\n")
            .replacingOccurrences(of: "claudeStartedAt: 2026-12-03T10:00:00+01:00\n", with: "completedDate: 2026-12-03\n")
        XCTAssertEqual(try edited(edits), expected)
    }

    func testANewListIsWrittenAsObsidianWritesIt() throws {
        XCTAssertEqual(
            try edited([.set("contexts", .list(["téléphone", "[[Dev]]"]))]),
            noteReplacing("+01:00\n---\n", with: "+01:00\ncontexts:\n  - téléphone\n  - \"[[Dev]]\"\n---\n")
        )
    }

    func testAppendingToAListKeepsItsItemsAndTheirQuotes() throws {
        XCTAssertEqual(
            try edited([.set("complete_instances", .list(["2026-07-04", "2026-07-07", "2026-12-02"]))], in: recurringNote),
            recurringReplacing("  - \"2026-07-07\"\n", with: "  - \"2026-07-07\"\n  - 2026-12-02\n")
        )
    }

    func testABareTextBecomesAList() throws {
        XCTAssertEqual(
            try edited([.set("skipped_instances", .list(["2026-04-27", "2026-12-02"]))], in: recurringNote),
            recurringReplacing("skipped_instances: 2026-04-27\n", with: "skipped_instances:\n  - 2026-04-27\n  - 2026-12-02\n")
        )
    }

    func testAnEmptyListIsWrittenAsObsidianWritesIt() throws {
        let instances = "complete_instances:\n  - 2026-07-04\n  - \"2026-07-07\"\n"
        XCTAssertEqual(try edited([.set("complete_instances", .list([]))], in: recurringNote), recurringReplacing(instances, with: "complete_instances: []\n"))
        XCTAssertEqual(try edited([.set("tags", .list(["linge"]))], in: recurringNote), recurringReplacing("tags: []\n", with: "tags:\n  - linge\n"))
    }

    func testAListReplacedByAOneLineValueLosesAllItsItems() throws {
        XCTAssertEqual(
            try edited([.set("complete_instances", .text("2026-12-02"))], in: recurringNote),
            recurringReplacing("complete_instances:\n  - 2026-07-04\n  - \"2026-07-07\"\n", with: "complete_instances: 2026-12-02\n")
        )
    }

    func testDeletingKeysRemovesEveryLineTheyHold() throws {
        let edits: [Frontmatter.Edit] = [.remove("recurrence"), .remove("recurrence_anchor"), .remove("complete_instances")]
        let expected = """
        ---
        name: Lessive
        status: todo
        scheduled: 2026-12-02T16:00
        skipped_instances: 2026-04-27
        tags: []
        ---
        Body
        """
        XCTAssertEqual(try edited(edits, in: recurringNote), expected)
    }

    func testMapsNestedListsAndMultiLineTextAreRefusedAndTheNoteStaysWhole() {
        for key in ["calendar", "summary", "tags", "reminders", "steps", "notes"] {
            var note = Frontmatter(text: taskNote, path: "t.md")
            for edit: Frontmatter.Edit in [.set(key, .text("x")), .set(key, .list(["x"])), .remove(key)] {
                XCTAssertThrowsError(try note.apply([.set("status", .text("done")), edit])) {
                    XCTAssertEqual($0 as? HelpyError, .frontmatterShapeUnknown(path: "t.md", key: key))
                }
            }
            XCTAssertEqual(note.text, taskNote, key)
        }
    }

    func testAQuoteThatDoesNotCloseOnItsLineIsRefused() {
        var note = Frontmatter(text: "---\nname: \"two\nlines\"\n---\n", path: "t.md")
        XCTAssertThrowsError(try note.apply([.set("name", .text("one"))])) {
            XCTAssertEqual($0 as? HelpyError, .frontmatterShapeUnknown(path: "t.md", key: "name"))
        }
    }

    func testANoteWithoutFrontmatterFailsLoud() {
        var note = Frontmatter(text: "Just text", path: "t.md")
        XCTAssertThrowsError(try note.apply([.set("status", .text("done"))])) {
            XCTAssertEqual($0 as? HelpyError, .missingFrontmatter("t.md"))
        }
    }
}
