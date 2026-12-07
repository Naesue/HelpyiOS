import XCTest
@testable import HelpyCore

/// The field-rules bridge on a stand-in bundle (`Fixtures.bridge`): that it loads the vault's
/// bundle, and that a task's importance is Helpy's answer, missing value included. Helpy's
/// own rule runs against the real Helpy in `scripts/check-helpy-bridge.mjs`.
final class TaskFieldsTests: XCTestCase {
    func task(importance: Int?) -> DayTask {
        DayTask(path: "Tâches/a.md", name: "Écrire", importance: importance, status: "todo")
    }

    func testAVaultWithoutHelpysBridgeFailsLoudNamingIt() throws {
        let (vault, root) = try Fixtures.fieldVault()
        try FileManager.default.removeItem(at: root.appendingPathComponent(Fixtures.bridgePath))
        XCTAssertThrowsError(try vault.fields()) { XCTAssertTrue(HelpyError.describe($0).contains("helpy-ios-bridge.js"), HelpyError.describe($0)) }
    }

    func testImportanceIsHelpysAnswerEvenWhenTheNoteHasNone() throws {
        let fields = try Fixtures.fieldVault().0.fields()
        XCTAssertEqual(try fields.importance(of: task(importance: 3)), 3)
        XCTAssertEqual(try fields.importance(of: task(importance: nil)), -7)
    }
}
