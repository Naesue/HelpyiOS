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
    claudeStartedAt: 2026-12-03T10:00:00+01:00
    ---
    ## Objectif

    status: todo stays in the body.
    """

    func edited(_ edits: [Frontmatter.Edit]) throws -> String {
        var note = Frontmatter(text: taskNote, path: "t.md")
        try note.apply(edits)
        return note.text
    }

    func noteReplacing(_ old: String, with new: String) -> String {
        taskNote.replacingOccurrences(of: old, with: new)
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

    func testListsMapsAndMultiLineTextAreRefusedAndTheNoteStaysWhole() {
        for key in ["agentWrites", "calendar", "summary", "tags"] {
            var note = Frontmatter(text: taskNote, path: "t.md")
            XCTAssertThrowsError(try note.apply([.set("status", .text("done")), .set(key, .text("x"))])) {
                XCTAssertEqual($0 as? HelpyError, .frontmatterShapeUnknown(path: "t.md", key: key))
            }
            XCTAssertThrowsError(try note.apply([.remove(key)])) {
                XCTAssertEqual($0 as? HelpyError, .frontmatterShapeUnknown(path: "t.md", key: key))
            }
            XCTAssertEqual(note.text, taskNote, key)
        }
    }

    func testAListReplacesTheKeysWholeValueAndNothingElse() throws {
        XCTAssertEqual(
            try edited([.setList("agentWrites", [.text("App/HelpyApp.swift"), .text("2026-12-13"), .text("[[Dev]]")])]),
            noteReplacing("""
              - HelpyCore/Sources/HelpyCore/ObsidianApp.swift
              - HelpyCore/Sources/HelpyCore/VaultHost.swift
            """, with: """
              - App/HelpyApp.swift
              - 2026-12-13
              - "[[Dev]]"
            """)
        )
    }

    func testAListReplacesAOneLineValueOrGoesJustBeforeTheClosingLine() throws {
        let edits: [Frontmatter.Edit] = [.setList("tags", [.text("dev"), .literal("3")]), .setList("complete_instances", [.text("2026-12-13")])]
        let expected = noteReplacing("tags: [dev, ios]\n", with: "tags:\n  - dev\n  - 3\n")
            .replacingOccurrences(of: "+01:00\n---\n", with: "+01:00\ncomplete_instances:\n  - 2026-12-13\n---\n")
        XCTAssertEqual(try edited(edits), expected)
    }

    func testAnEmptyListIsWrittenOnTheKeysLine() throws {
        XCTAssertEqual(
            try edited([.setList("agentWrites", [])]),
            noteReplacing("agentWrites:\n  - HelpyCore/Sources/HelpyCore/ObsidianApp.swift\n  - HelpyCore/Sources/HelpyCore/VaultHost.swift\n", with: "agentWrites: []\n")
        )
    }

    func testAListSpreadOverBlankLinesIsReplacedWholeAndTheBlankLineAfterItStays() throws {
        var note = Frontmatter(text: "---\ncomplete_instances:\n  - 2026-03-17\n\n  - 2026-12-04\n\nstatus: todo\n---\n", path: "t.md")
        try note.apply([.setList("complete_instances", [.text("2026-03-17"), .text("2026-12-04"), .text("2026-12-13")])])
        XCTAssertEqual(note.text, "---\ncomplete_instances:\n  - 2026-03-17\n  - 2026-12-04\n  - 2026-12-13\n\nstatus: todo\n---\n")
    }

    func testAListReplacesALoneValue() throws {
        XCTAssertEqual(try edited([.setList("status", [.text("todo"), .text("done")])]), noteReplacing("\nstatus: todo\n", with: "\nstatus:\n  - todo\n  - done\n"))
    }

    func testAListOverAValueThatRunsOntoTheNextLinesIsRefusedAndTheNoteStaysWhole() {
        for text in ["---\ntags: [dev,\n  ios]\n---\n", "---\nname: \"two\nlines\"\n---\n", "---\nsummary: |\n  two\n---\n"] {
            let key = String(text.dropFirst(4).prefix { $0 != ":" })
            var note = Frontmatter(text: text, path: "t.md")
            XCTAssertThrowsError(try note.apply([.setList(key, [.text("x")])])) {
                XCTAssertEqual($0 as? HelpyError, .frontmatterShapeUnknown(path: "t.md", key: key))
            }
            XCTAssertEqual(note.text, text)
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
