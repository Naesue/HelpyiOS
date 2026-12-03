import XCTest
@testable import HelpyCore

/// The task bridge to Helpy's code, run on stand-in modules (`Fixtures.taskSources`): what it
/// asks Helpy's container for, what it supplies, and how a failure comes back. Helpy's own
/// start, stop and done run against the real Helpy in `scripts/check-helpy-bridge.mjs`.
final class TaskBridgeTests: XCTestCase {
    static let task = "---\ntype: task\nstatus: todo\n---\nBody\n"
    let path = "Tâches/a.md"

    func onDisk(_ root: URL) throws -> String {
        try String(contentsOf: root.appendingPathComponent(path), encoding: .utf8)
    }

    func testTheBridgeAsksHelpysContainerForItsServicesFromItsRegistries() throws {
        let (vault, _) = try Fixtures.taskBridgeVault([path: Self.task])
        let context = try TaskBridge(files: vault.files, cache: vault.cache).runtime.context
        XCTAssertEqual(context.evaluateScript("bootstrapped.names")?.toArray() as? [String], Fixtures.taskBridgeNames)
        XCTAssertEqual(context.evaluateScript("bootstrapped.registryPaths")?.toArray() as? [String], Fixtures.taskRegistryPaths)
    }

    func testAStartRunsHelpysActionAndHelpyRepublishesTheDay() throws {
        let (vault, root) = try Fixtures.taskBridgeVault([path: Self.task])
        try vault.start(path)
        XCTAssertEqual(try vault.day().today, "2026-12-04")
        let note = try onDisk(root)
        let uuid = "[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}"
        XCTAssertNotNil(note.range(of: #"^---\ntype: task\nstatus: doing\nstarted: "?2\d{3}-\d\d-\d\dT[^\n]+\nchrono: "?\#(uuid)"?\n---\nBody\n$"#, options: .regularExpression), note)
        XCTAssertTrue(FileManager.default.fileExists(atPath: vault.cache.url.path), "the parses are kept for the next tap")
    }

    func testStopAndCompleteRunTheirOwnAction() throws {
        let (vault, root) = try Fixtures.taskBridgeVault([path: Self.task])
        try vault.complete(path)
        XCTAssertTrue(try onDisk(root).contains("\nstatus: done\n"))
        try vault.stop(path)
        XCTAssertTrue(try onDisk(root).contains("\nstatus: todo\n"))
    }

    func testHelpysOwnErrorReachesTheTileAsItsMessage() throws {
        let (vault, _) = try Fixtures.taskBridgeVault([:])
        XCTAssertThrowsError(try vault.complete("Tâches/absente.md")) {
            XCTAssertEqual($0 as? HelpyError, .helpyCodeFailed("Tâche introuvable : Tâches/absente.md"))
        }
    }

    func testARefreshThatPublishesNothingFailsLoud() throws {
        let desktop = Fixtures.sidecarRegistry(className: "DesktopSidecarIndex")
        let (vault, _) = try Fixtures.taskBridgeVault([path: Self.task, Fixtures.sidecarRegistryPath: desktop])
        XCTAssertThrowsError(try vault.start(path)) { XCTAssertEqual($0 as? HelpyError, .indexNotRewritten) }
    }
}
