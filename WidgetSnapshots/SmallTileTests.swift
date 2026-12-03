import XCTest

/// How the small tile pages Helpy's list while she picks.
final class SmallTileTests: XCTestCase {
    func tasks(_ count: Int) -> [TileTask] {
        (0..<count).map { TileTask(name: "Tâche \($0)", path: "Tâches/\($0).md", level: 2) }
    }

    func testEachPageShowsTheNextTasksInHelpysOrder() {
        let page = PickerPage(tasks(5), page: 1)
        XCTAssertEqual(page.tasks.map(\.name), ["Tâche 2", "Tâche 3"])
        XCTAssertEqual(page.pageCount, 3)
        XCTAssertEqual(PickerPage(tasks(5), page: 2).tasks.map(\.name), ["Tâche 4"])
    }

    func testTheArrowGoesBackToTheFirstPageAfterTheLast() {
        XCTAssertEqual(PickerPage.after(0, count: 5), 1)
        XCTAssertEqual(PickerPage.after(2, count: 5), 0)
        XCTAssertEqual(PickerPage.after(0, count: 2), 0)
    }

    /// The list got shorter since she paged it: she sees its first page, never an empty one.
    func testAPagePastTheEndOfAShorterListIsItsFirst() {
        let page = PickerPage(tasks(3), page: 4)
        XCTAssertEqual(page.page, 0)
        XCTAssertEqual(page.tasks.map(\.name), ["Tâche 0", "Tâche 1"])
    }
}
