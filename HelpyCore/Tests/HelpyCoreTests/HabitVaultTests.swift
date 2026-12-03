import XCTest
@testable import HelpyCore

/// The bridge to Helpy's code, run on stand-in modules (`Fixtures.helpySources`).
final class HabitVaultTests: XCTestCase {
    let todayPath = Fixtures.todayPath

    func testProgressShowsHelpysCountsInSidecarOrder() throws {
        let (vault, _) = try Fixtures.vault([todayPath: Fixtures.note(habits: ["stretch: 2", "reading: 1"])])
        let progress = try vault.progress()
        XCTAssertEqual(progress.map(\.id), ["reading", "stretch", "cards"])
        XCTAssertEqual(progress.map(\.done), [1, 2, 0])
    }

    /// The habit tile never reads tasks, so a task row it cannot decode leaves it alone.
    func testProgressReadsItsHabitsWhenATaskRowHasANumericName() throws {
        let index = Fixtures.index(tasks: Fixtures.dayTasks + [Fixtures.numericNameTask])
        let (vault, _) = try Fixtures.vault([HabitVault.sidecarPath: index, todayPath: Fixtures.note(habits: ["reading: 1"])])
        XCTAssertEqual(try vault.progress().map(\.done), [1, 0, 0])
    }

    func testBumpWritesTheValueHelpyComputesAndReturnsTheNewProgress() throws {
        let (vault, root) = try Fixtures.vault([todayPath: Fixtures.note(habits: ["reading: 1"])])
        let progress = try vault.bump("reading")
        let text = try String(contentsOf: root.appendingPathComponent(todayPath), encoding: .utf8)
        XCTAssertEqual(text, Fixtures.note(habits: ["reading: 2"]))
        XCTAssertEqual(progress.map(\.done), [2, 0, 0])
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

    func testADependencyTheIPhoneDoesNotProvideFailsLoud() throws {
        let registryPath = "_app/CustomJS/src/domain/habit/habit.registry.js"
        let registry = Fixtures.habitRegistry(actionDependencies: #"["obsidianHabitAdapter", "notificationService"]"#)
        let (vault, _) = try Fixtures.vault([registryPath: registry, todayPath: Fixtures.note(habits: [])])
        XCTAssertThrowsError(try vault.progress()) { XCTAssertTrue(HelpyError.describe($0).contains("Component not found: notificationService")) }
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
