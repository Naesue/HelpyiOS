import XCTest
@testable import HelpyCore

/// The bridge to Helpy's code, run on a stand-in bundle (`Fixtures.bridge`).
final class HabitVaultTests: XCTestCase {
    let todayPath = Fixtures.todayPath

    func testProgressShowsHelpysCountsInSidecarOrder() throws {
        let (vault, _) = try Fixtures.vault([todayPath: Fixtures.note(habits: ["stretch: 2", "reading: 1"])])
        let progress = try vault.progress()
        XCTAssertEqual(progress.map(\.id), ["reading", "stretch", "cards"])
        XCTAssertEqual(progress.map(\.done), [1, 2, 0])
    }

    func testAFractionalCountFromHelpyCrossesAsItself() throws {
        let (vault, _) = try Fixtures.vault([todayPath: Fixtures.note(habits: ["reading: 0.5"])])
        XCTAssertEqual(try vault.progress().map(\.done), [0.5, 0, 0])
    }

    func testBumpWritesTheValueHelpyComputesAndReturnsTheNewProgress() throws {
        let (vault, root) = try Fixtures.vault([todayPath: Fixtures.note(habits: ["reading: 1"])])
        let progress = try vault.bump("reading")
        let text = try String(contentsOf: root.appendingPathComponent(todayPath), encoding: .utf8)
        XCTAssertEqual(text, Fixtures.note(habits: ["reading: 2"]))
        XCTAssertEqual(progress.map(\.done), [2, 0, 0])
    }

    func testATapCountsAHabitHelpyDoesNotFillItself() throws {
        let (vault, root) = try Fixtures.vault([todayPath: Fixtures.note(habits: ["reading: 1"])])
        try vault.tap("reading")
        let text = try String(contentsOf: root.appendingPathComponent(todayPath), encoding: .utf8)
        XCTAssertEqual(text, Fixtures.note(habits: ["reading: 2"]))
    }

    func testATapOnAHabitHelpyFillsItselfWritesNothing() throws {
        let note = Fixtures.note(habits: ["cards:", "  version: 1"])
        let (vault, root) = try Fixtures.vault([todayPath: note])
        try vault.tap("cards")
        XCTAssertEqual(try String(contentsOf: root.appendingPathComponent(todayPath), encoding: .utf8), note)
    }

    func testATapOnAHabitHelpyDoesNotKnowFailsLoud() throws {
        let (vault, _) = try Fixtures.vault([todayPath: Fixtures.note(habits: [])])
        XCTAssertThrowsError(try vault.tap("yoga")) { XCTAssertEqual($0 as? HelpyError, .helpyCodeFailed("Habitude inconnue: yoga")) }
    }

    func testHelpysOwnErrorReachesTheTileAsItsMessage() throws {
        let (vault, _) = try Fixtures.vault([:])
        XCTAssertThrowsError(try vault.bump("reading")) { XCTAssertEqual($0 as? HelpyError, .helpyCodeFailed("Note du jour introuvable")) }
    }

    func testAPortRefusalTravelsThroughHelpysCodeAndBack() throws {
        let (vault, _) = try Fixtures.vault([todayPath: Fixtures.note(habits: ["cards:", "  version: 1"])])
        XCTAssertThrowsError(try vault.bump("cards")) {
            XCTAssertEqual($0 as? HelpyError, .helpyCodeFailed(HelpyError.nonNumericHabit("cards").message))
        }
    }

    func testAVaultWithoutHelpysBridgeFailsLoudNamingIt() throws {
        let (vault, root) = try Fixtures.vault([todayPath: Fixtures.note(habits: [])])
        try FileManager.default.removeItem(at: root.appendingPathComponent(Fixtures.bridgePath))
        XCTAssertThrowsError(try vault.progress()) { XCTAssertTrue(HelpyError.describe($0).contains("helpy-ios-bridge.js"), HelpyError.describe($0)) }
    }

    func testUnknownSidecarSchemaFailsLoud() throws {
        let sidecar = #"{"schema": 3, "habits": {"definitions": []}}"#
        let (vault, _) = try Fixtures.vault([HabitVault.sidecarPath: sidecar])
        XCTAssertThrowsError(try vault.progress()) { XCTAssertEqual($0 as? HelpyError, .unsupportedSidecarSchema(3)) }
    }

    func testAppBundleIDIsRecoveredFromTheWidgets() {
        XCTAssertEqual(SharedContainer.appBundleID(from: "io.example.habits.TEAM.widgets"), "io.example.habits.TEAM")
        XCTAssertEqual(SharedContainer.appBundleID(from: "io.example.habits.TEAM"), "io.example.habits.TEAM")
    }
}
