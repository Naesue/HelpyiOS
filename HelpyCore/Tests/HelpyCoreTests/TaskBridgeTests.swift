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

    /// Noon on that day of December 2026, on the device's clock.
    func noon(_ day: Int) -> Date {
        Calendar(identifier: .gregorian).date(from: DateComponents(year: 2026, month: 12, day: day, hour: 12))!
    }

    func testTheBridgeAsksHelpysContainerForItsTwoServicesOnly() throws {
        let (vault, _) = try Fixtures.taskBridgeVault([path: Self.task])
        let context = try TaskBridge(files: vault.files, cache: vault.cache).runtime.context
        XCTAssertEqual(context.evaluateScript("bootstrapped.names")?.toArray() as? [String], ["taskChronoActions", "sidecarIndex"])
        XCTAssertEqual(context.evaluateScript("bootstrapped.registryPaths")?.toArray() as? [String], Fixtures.taskRegistryPaths)
    }

    func testEveryServiceARegistryExposesIsOnWindowCustomJS() throws {
        let (vault, _) = try Fixtures.taskBridgeVault([path: Self.task])
        let context = try TaskBridge(files: vault.files, cache: vault.cache).runtime.context
        let names = context.evaluateScript("Object.getOwnPropertyNames(window.customJS).sort()")?.toArray() as? [String]
        XCTAssertEqual(names, ["dateArithmetic", "taskChronoActions"])
    }

    func testTodaysDayIsReadAsHelpyPublishedIt() throws {
        let (vault, _) = try Fixtures.taskBridgeVault([:])
        XCTAssertEqual(try vault.day(on: noon(3)).today, "2026-12-03")
    }

    func testAfterMidnightHelpysRefreshAloneRepublishesTheDay() throws {
        let (vault, root) = try Fixtures.taskBridgeVault([path: Self.task])
        XCTAssertEqual(try vault.day(on: noon(4)).today, "2026-12-04")
        XCTAssertEqual(try onDisk(root), Self.task)
        XCTAssertTrue(FileManager.default.fileExists(atPath: vault.cache.url.path), "the parses are kept for the next boot")
    }

    func testARefreshThatPublishesAnotherDateFailsLoud() throws {
        let (vault, _) = try Fixtures.taskBridgeVault([:])
        XCTAssertThrowsError(try vault.day(on: noon(5))) {
            XCTAssertEqual($0 as? HelpyError, .dayNotToday(published: "2026-12-04", device: "2026-12-05"))
        }
    }

    func testAFailedRefreshAfterMidnightReachesTheTile() throws {
        let desktop = Fixtures.sidecarRegistry(className: "DesktopSidecarIndex")
        let (vault, _) = try Fixtures.taskBridgeVault([Fixtures.sidecarRegistryPath: desktop])
        XCTAssertThrowsError(try vault.day(on: noon(4))) { XCTAssertEqual($0 as? HelpyError, .indexNotRewritten) }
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

    /// ■ on a chrono the day shows running stops it; ▶ on any other starts it.
    func testTheChronoToggleStopsARunningTaskAndStartsAnyOther() throws {
        let running = "Tâches/write.md"
        let (vault, root) = try Fixtures.taskBridgeVault([path: Self.task, running: "---\ntype: task\nstatus: doing\n---\nBody\n"])
        try vault.toggleChrono(running)
        XCTAssertTrue(try String(contentsOf: root.appendingPathComponent(running), encoding: .utf8).contains("\nstatus: todo\n"))
        try vault.toggleChrono(path)
        XCTAssertTrue(try onDisk(root).contains("\nstatus: doing\n"))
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
