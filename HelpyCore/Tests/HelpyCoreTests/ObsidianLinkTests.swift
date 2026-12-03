import XCTest
@testable import HelpyCore

/// A tile opens these `obsidian://` links itself: a `helpy://` link would open the Helpy app first.
final class ObsidianLinkTests: XCTestCase {
    func testATaskLinkOpensItsModalByUUID() {
        let link = ObsidianLink.task(at: "o3.Contenu/Quotidien/Tâches/6c1504e3-225e.md")
        XCTAssertEqual(link.url.absoluteString, "obsidian://helpy-open-task?uuid=6c1504e3-225e")
    }

    func testThePlusOpensHelpysNewTask() {
        XCTAssertEqual(ObsidianLink.newTask.url.absoluteString, "obsidian://helpy-add-task")
    }

    func testTheAgendaTileOpensHelpysToday() {
        XCTAssertEqual(ObsidianLink.today.url.absoluteString, "obsidian://helpy-open-today")
    }
}
