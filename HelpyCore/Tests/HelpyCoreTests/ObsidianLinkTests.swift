import XCTest
@testable import HelpyCore

/// A tile's links: an `obsidian://` one goes through the Helpy app to Obsidian, a `helpy://` one stays in the app.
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

    func testChoisirOpensTheAppsList() {
        XCTAssertEqual(AppLink.chooseTask.absoluteString, "helpy://choisir")
    }
}
