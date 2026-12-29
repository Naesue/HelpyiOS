import XCTest
@testable import HelpyCore

/// The task bridge to Helpy's code, run on a stand-in bundle (`Fixtures.bridge`): that it loads
/// the vault's bundle, what it supplies, and how a failure comes back. Helpy's own
/// start, stop and done run against the real Helpy in `scripts/check-helpy-bridge.mjs`.
final class TaskBridgeTests: XCTestCase {
    static let task = "---\ntype: task\nstatus: todo\n---\nBody\n"
    let path = "Tâches/a.md"

    func onDisk(_ root: URL) throws -> String {
        try String(contentsOf: root.appendingPathComponent(path), encoding: .utf8)
    }

    func testAVaultWithoutHelpysBridgeFailsLoudNamingIt() throws {
        let (vault, root) = try Fixtures.taskBridgeVault([path: Self.task])
        try FileManager.default.removeItem(at: root.appendingPathComponent(Fixtures.bridgePath))
        XCTAssertThrowsError(try vault.start(path)) { XCTAssertTrue(HelpyError.describe($0).contains("helpy-ios-bridge.js"), HelpyError.describe($0)) }
    }

    func testAStartRunsHelpysActionAndReturnsTheDayHelpyRepublished() throws {
        let (vault, root) = try Fixtures.taskBridgeVault([path: Self.task])
        XCTAssertEqual(try vault.start(path).today, "2026-12-04")
        let note = try onDisk(root)
        let uuid = "[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}"
        XCTAssertNotNil(note.range(of: #"^---\ntype: task\nstatus: doing\nstarted: "?2\d{3}-\d\d-\d\dT[^\n]+\nchrono: "?\#(uuid)"?\n---\nBody\n$"#, options: .regularExpression), note)
        XCTAssertTrue(FileManager.default.fileExists(atPath: vault.cache.url.path), "the parses are kept for the next tap")
    }

    func testStopAndCompleteRunTheirOwnAction() throws {
        let (vault, root) = try Fixtures.taskBridgeVault([path: Self.task])
        _ = try vault.complete(path)
        XCTAssertTrue(try onDisk(root).contains("\nstatus: done\n"))
        _ = try vault.stop(path)
        XCTAssertTrue(try onDisk(root).contains("\nstatus: todo\n"))
    }

    func testAFinishKeepsTheDayItWasTickedFrom() throws {
        let (vault, root) = try Fixtures.taskBridgeVault([path: Self.task])
        let finished = try vault.finish(path)
        XCTAssertTrue(try onDisk(root).contains("\nstatus: done\n"))
        XCTAssertEqual(finished.path, path)
        XCTAssertEqual(try finished.dayBefore(), try Fixtures.taskVault(Fixtures.index()).day())
        XCTAssertEqual(try vault.day().today, "2026-12-04")
    }

    func testPastMidnightHelpyPublishesTheNewDay() throws {
        let (vault, _) = try Fixtures.taskBridgeVault([path: Self.task])
        XCTAssertEqual(try vault.day(on: Fixtures.date(2026, 12, 4)).today, "2026-12-04")
        XCTAssertEqual(try vault.day().today, "2026-12-04", "the index itself is the new day's")
    }

    func testADayAlreadyPublishedIsReadWithoutARefresh() throws {
        let (vault, _) = try Fixtures.taskBridgeVault([path: Self.task])
        XCTAssertEqual(try vault.day(on: Fixtures.date(2026, 12, 3)).today, "2026-12-03")
        XCTAssertEqual(try vault.day().today, "2026-12-03")
    }

    func testADayHelpyStillPublishesForAnotherDateFailsLoud() throws {
        let (vault, _) = try Fixtures.taskBridgeVault([path: Self.task])
        XCTAssertThrowsError(try vault.day(on: Fixtures.date(2026, 12, 5))) { XCTAssertEqual($0 as? HelpyError, .dayNotToday) }
    }

    func testHelpysOwnErrorReachesTheTileAsItsMessage() throws {
        let (vault, _) = try Fixtures.taskBridgeVault([:])
        XCTAssertThrowsError(try vault.complete("Tâches/absente.md")) {
            XCTAssertEqual($0 as? HelpyError, .helpyCodeFailed("Tâche introuvable : Tâches/absente.md"))
        }
    }

    func testARefreshThatPublishesNothingFailsLoud() throws {
        let (vault, _) = try Fixtures.taskBridgeVault([path: Self.task], nextIndex: nil)
        XCTAssertThrowsError(try vault.start(path)) { XCTAssertEqual($0 as? HelpyError, .indexNotRewritten) }
    }
}
