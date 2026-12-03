import XCTest
@testable import HelpyCore

/// A quoted value is one text only when its quote closes at its end (`Frontmatter.Quote`).
final class FrontmatterQuoteTests: XCTestCase {
    /// `- "a": "b"` is a map with a quoted key, not the text `a": "b`.
    func testAQuotedMapItemIsRefusedLikeAnyMap() {
        for item in [#"- "a": "b""#, "- 'a': 'b'"] {
            let text = "---\naliases:\n  \(item)\n---\n"
            var note = Frontmatter(text: text, path: "t.md")
            XCTAssertThrowsError(try note.apply([.set("aliases", .list(["c"]))]), item) {
                XCTAssertEqual($0 as? HelpyError, .frontmatterShapeUnknown(path: "t.md", key: "aliases"))
            }
            XCTAssertEqual(note.text, text, item)
        }
    }

    func testQuotedItemsWithInnerQuotesStayTexts() throws {
        let text = "---\naliases:\n  - \"a: b\"\n  - 'it''s'\n  - \"say \\\"hi\\\"\"\n---\n"
        var note = Frontmatter(text: text, path: "t.md")
        try note.apply([.set("aliases", .list(["a: b", "it's", "say \"hi\"", "c"]))])
        XCTAssertEqual(note.text, "---\naliases:\n  - \"a: b\"\n  - 'it''s'\n  - \"say \\\"hi\\\"\"\n  - c\n---\n")
    }
}
