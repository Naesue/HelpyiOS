import SwiftUI
import XCTest

/// The small task tile in each state of `maquette.html`, to hold against `#petit-en-cours`,
/// `#petit-rien-en-cours`, `#petit-sans-heure` and `#petit-en-retard`, plus the « +1 » of a second
/// chrono, a tap failure and the red banner.
@MainActor
final class SmallTileSnapshotTests: XCTestCase {
    /// 16:00, so the suggested task at 16:30 is « dans 30 min » as in the maquette. Today, since
    /// the session timer counts from the real clock.
    let now = Calendar.current.date(bySettingHour: 16, minute: 0, second: 0, of: Date())!

    func task(_ name: String, level: Int) -> TileTask {
        TileTask(name: name, path: "Tâches/\(name).md", level: level)
    }

    /// The maquette's « 1:12:18 » session and « 1 h 40 en tout », drawn now.
    func running(othersRunning: Int) -> SmallTile {
        .running(task("Repasser les chemises", level: 3), openStart: Date().addingTimeInterval(-(72 * 60 + 18)),
                 closedTotalMs: 28 * 60_000, othersRunning: othersRunning)
    }

    /// A running tile is drawn at the real clock, the others at `now`.
    func render(_ name: String, _ state: TileState<SmallTile>, notices: [String] = []) throws {
        let entry = TaskTileEntry(date: state.isRunning ? Date() : now, state: state, notices: notices)
        try SnapshotRenderer.render(name, size: SnapshotRenderer.small) {
            SmallTaskTileView(entry: entry).background(SmallTaskTileView.Background(entry: entry))
        }
    }

    func testRunning() throws {
        try render("petit-en-cours", .loaded(running(othersRunning: 0)))
    }

    func testRunningWithAnotherChrono() throws {
        try render("petit-en-cours-plus-un", .loaded(running(othersRunning: 1)))
    }

    func testNextWithAnHour() throws {
        let tile = SmallTile.suggested(task("Appeler le plombier", level: 2), start: now.addingTimeInterval(30 * 60), daysLate: nil, position: 0, count: 4)
        try render("petit-rien-en-cours", .loaded(tile))
    }

    func testNextWithoutAnHour() throws {
        let tile = SmallTile.suggested(task("Renvoyer le colis", level: 3), start: nil, daysLate: nil, position: 1, count: 4)
        try render("petit-sans-heure", .loaded(tile))
    }

    func testNextLate() throws {
        let tile = SmallTile.suggested(task("Payer le loyer", level: 4), start: nil, daysLate: 3, position: 2, count: 4)
        try render("petit-en-retard", .loaded(tile))
    }

    /// Her real list of 2026-12-03: nine tasks, no hour, too many for dots.
    func testALongListAndNoImportance() throws {
        let tile = SmallTile.suggested(task("Trier devant lit", level: 0), start: nil, daysLate: nil, position: 2, count: 9)
        try render("petit-longue-liste", .loaded(tile))
    }

    func testATapFailureKeepsTheButtons() throws {
        try render("petit-echec-tap", .loaded(running(othersRunning: 0)), notices: ["« Repasser les chemises » : Tâche introuvable"])
    }

    func testNothingLeftToSuggest() throws {
        try render("petit-rien-a-proposer", .loaded(.nothingToSuggest))
    }

    func testTheRedBanner() throws {
        try render("petit-erreur", .failed("Helpy a republié la journée, mais pas à la date de l’iPhone."))
    }
}

private extension TileState where Content == SmallTile {
    var isRunning: Bool {
        guard case .loaded(let tile) = self, case .running = tile else { return false }
        return true
    }
}
