import XCTest
@testable import HelpyCore

/// « Actualiser les widgets » (the app's `RefreshWidgetsIntent`) reloads through `reloadEvery`.
final class HelpyWidgetKindTests: XCTestCase {
    func testRefreshingReloadsEveryHelpyWidget() {
        var reloaded: [String] = []
        HelpyWidgetKind.reloadEvery { reloaded.append($0) }
        XCTAssertEqual(reloaded, ["HabitWidget", "SmallTaskWidget", "AgendaWidget"])
    }
}
