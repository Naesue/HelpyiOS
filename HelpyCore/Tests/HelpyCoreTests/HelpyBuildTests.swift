import XCTest
@testable import HelpyCore

/// A failure of Helpy's code, as it reaches the app and the red tile, names the date of the
/// Helpy build the vault holds: on 2026-12-03 her phone ran a build of 2 déc. 23:59 while the
/// bridge needed `bootstrapFor`, which landed at 01:55.
final class HelpyBuildTests: XCTestCase {
    let paris = TimeZone(identifier: "Europe/Paris")!
    let manifest = #"{"generated":"2026-12-02T22:59:25.144Z","buildId":"sha256:2a3b","fileCount":415}"#

    /// A bump with no daily note, which Helpy's stand-in action refuses.
    func failingBump(_ files: [String: String]) throws -> Error {
        let (vault, _) = try Fixtures.vault(files)
        var thrown: Error?
        XCTAssertThrowsError(try HelpyBuild.dating(failuresIn: vault.files, zone: paris) { try vault.bump("reading") }) { thrown = $0 }
        return try XCTUnwrap(thrown)
    }

    func testHelpysFailureNamesTheDateOfThePhonesBuild() throws {
        let error = try failingBump([HelpyBuild.manifestPath: manifest])
        XCTAssertEqual(error as? HelpyError, .helpyCodeFailedInBuild("Note du jour introuvable", built: "2 déc. 23:59"))
        XCTAssertEqual(HelpyError.describe(error),
                       "Note du jour introuvable · Code de Helpy sur cet iPhone : 2 déc. 23:59. S’il est ancien, ouvre Obsidian pour le synchroniser.")
    }

    func testAMissingManifestIsItsOwnFailureAndKeepsHelpysMessage() throws {
        guard case .helpyCodeFailedInUnknownBuild(let message, _)? = try failingBump([:]) as? HelpyError else {
            return XCTFail("a missing manifest must fail as helpyCodeFailedInUnknownBuild")
        }
        XCTAssertEqual(message, "Note du jour introuvable")
    }

    func testAnUnreadableDateIsItsOwnFailure() throws {
        let error = try failingBump([HelpyBuild.manifestPath: #"{"generated":"hier soir"}"#])
        XCTAssertEqual(error as? HelpyError,
                       .helpyCodeFailedInUnknownBuild("Note du jour introuvable", detail: HelpyError.buildDateUnreadable("hier soir").message))
    }

    func testAnyOtherFailurePassesUnchanged() throws {
        let (vault, _) = try Fixtures.vault([:])
        XCTAssertThrowsError(try HelpyBuild.dating(failuresIn: vault.files) { () throws -> Void in throw HelpyError.dayNotPublished }) {
            XCTAssertEqual($0 as? HelpyError, .dayNotPublished)
        }
    }
}
