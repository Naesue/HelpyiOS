import XCTest
@testable import HelpyCore

/// Helpy's faces read from the vault, drawn by the app's « Choisir une tâche ».
final class HelpyFaceTests: XCTestCase {
    /// Helpy's `importance-3.svg` of 2026-12-03, as the vault holds it.
    let importance3 = #"<svg width="24" height="24" viewBox="0 0 24 24" fill="none" xmlns="http://www.w3.org/2000/svg"><circle cx="6.8" cy="9.8" r="1.7" fill="currentColor"/><path d="M16.4 10 L20 9.5" fill="none" stroke="currentColor" stroke-width="2.1" stroke-linecap="round" stroke-linejoin="round"/><path d="M7.6 14.8 Q11.8 21 16.4 14.4" fill="none" stroke="currentColor" stroke-width="2.1" stroke-linecap="round" stroke-linejoin="round"/></svg>"#

    func testAFaceKeepsHelpysDotsAndStrokes() throws {
        XCTAssertEqual(try HelpyFace(svg: importance3, source: "importance-3.svg").marks, [
            .dot(x: 6.8, y: 9.8, radius: 1.7),
            .stroke([.move(x: 16.4, y: 10), .line(x: 20, y: 9.5)], width: 2.1),
            .stroke([.move(x: 7.6, y: 14.8), .quad(controlX: 11.8, controlY: 21, x: 16.4, y: 14.4)], width: 2.1),
        ])
    }

    func testTheVaultsFaceIsReadFromHelpysAssets() throws {
        let vault = TaskVault(root: try Fixtures.write([HelpyFace.path(level: 3): importance3]), cacheFolder: try Fixtures.cacheFolder())
        XCTAssertEqual(try vault.face(level: 3), try HelpyFace(svg: importance3, source: "importance-3.svg"))
    }

    func testAShapeTheAppCannotDrawFailsLoud() {
        let svg = #"<svg viewBox="0 0 24 24"><rect x="1" y="1" width="4" height="4"/></svg>"#
        XCTAssertThrowsError(try HelpyFace(svg: svg, source: "importance-0.svg")) {
            XCTAssertEqual($0 as? HelpyError, .faceUnreadable(path: "importance-0.svg", detail: "forme <rect> inconnue"))
        }
    }

    func testAPathCommandTheAppCannotDrawFailsLoud() {
        let svg = #"<svg viewBox="0 0 24 24"><path d="M8 16 C9 17 15 17 16 16" stroke-width="2"/></svg>"#
        XCTAssertThrowsError(try HelpyFace(svg: svg, source: "importance-2.svg")) {
            XCTAssertEqual($0 as? HelpyError, .faceUnreadable(path: "importance-2.svg", detail: "commande de tracé « C » inconnue"))
        }
    }
}
