import XCTest
@testable import HelpyCore

/// The field-rules bridge on stand-in modules (`Fixtures.fieldSources`): what it asks Helpy's
/// container for, and that a task's importance is Helpy's answer, missing value included. Helpy's
/// own rule runs against the real Helpy in `scripts/check-helpy-bridge.mjs`.
final class TaskFieldsTests: XCTestCase {
    func task(importance: Int?) -> DayTask {
        DayTask(path: "Tâches/a.md", name: "Écrire", importance: importance, status: "todo")
    }

    func testTheBridgeAsksHelpysContainerForTheFieldRules() throws {
        let context = try Fixtures.fieldVault().fields().runtime.context
        XCTAssertEqual(context.evaluateScript("bootstrapped.names")?.toArray() as? [String], ["taskFieldRulesClass"])
        XCTAssertEqual(context.evaluateScript("bootstrapped.registryPaths")?.toArray() as? [String], Array(Fixtures.taskRegistryPaths.prefix(2)))
    }

    func testImportanceIsHelpysAnswerEvenWhenTheNoteHasNone() throws {
        let fields = try Fixtures.fieldVault().fields()
        XCTAssertEqual(try fields.importance(of: task(importance: 3)), 3)
        XCTAssertEqual(try fields.importance(of: task(importance: nil)), -7)
    }
}
