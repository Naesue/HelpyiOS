import XCTest
@testable import HelpyCore

final class ObsidianLinkTests: XCTestCase {
    func testATaskLinkOpensItsModalByUUID() {
        let link = ObsidianLink.task(at: "o3.Contenu/Quotidien/Tâches/6c1504e3-225e.md")
        XCTAssertEqual(link.url.absoluteString, "obsidian://helpy-open-task?uuid=6c1504e3-225e")
    }

    func testThePlusOpensHelpysNewTask() throws {
        XCTAssertEqual(ObsidianLink.newTask.url.absoluteString, "obsidian://helpy-add-task")
        XCTAssertEqual(try ObsidianLink(forwardedBy: ObsidianLink.newTask.widgetURL), .newTask)
    }

    func testTheAppGetsBackTheLinkTheWidgetCarried() throws {
        let link = ObsidianLink.task(at: "Tâches/a b.md")
        XCTAssertEqual(link.widgetURL.scheme, "helpy")
        XCTAssertEqual(try ObsidianLink(forwardedBy: link.widgetURL), link)
    }

    func testOnlyAnObsidianLinkIsForwarded() {
        for text in ["helpy://obsidian?url=https%3A%2F%2Fexample.com", "helpy://elsewhere?url=obsidian%3A%2F%2Fx", "helpy://obsidian"] {
            XCTAssertThrowsError(try ObsidianLink(forwardedBy: URL(string: text)!)) {
                XCTAssertEqual($0 as? HelpyError, .linkNotForObsidian(text))
            }
        }
    }
}
