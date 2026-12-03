import HelpyCore
import SwiftUI
import XCTest

/// The small task tile in each state of `maquette.html`, to hold against `#petit-en-cours`,
/// `#petit-rien-en-cours`, `#petit-sans-heure` and `#petit-en-retard`, plus the « +1 » of a second
/// task « en cours », a task paused or never started, « Choisir » and its list, a tap failure and
/// the red banner.
@MainActor
final class SmallTileSnapshotTests: XCTestCase {
    /// 16:00, so the suggested task at 16:30 is « dans 30 min » as in the maquette. Today, since
    /// the session timer counts from the real clock.
    let now = Calendar.current.date(bySettingHour: 16, minute: 0, second: 0, of: Date())!

    func task(_ name: String, level: Int) -> TileTask {
        TileTask(name: name, path: "Tâches/\(name).md", level: level)
    }

    /// The maquette's « 1:12:18 » session and « 1 h 40 en tout », drawn now.
    func running(othersDoing: Int) -> SmallTile {
        .enCours(task("Repasser les chemises", level: 3), chrono: .open(openStart: Date().addingTimeInterval(-(72 * 60 + 18)), closedTotalMs: 28 * 60_000),
                 othersDoing: othersDoing)
    }

    /// Her list of 2026-12-03 as Helpy published it in `next`, names as published.
    var herNext: [TileTask] {
        [task("Lessive", level: 4), task("Trier devant lit", level: 3), task("Ranger autour lit", level: 3), task("Chercher colis", level: 2),
         task("Ajouter custom icones sur iPad [yo](shortcuts://run-shortcut?name=MinuteurFlex&input=10)", level: 1),
         task("Voiture fonctionnelle", level: 3), task("Trouver cadeaux", level: 3), task("Faire pour Noël jeux-vidéo", level: 3)]
    }

    /// A running tile is drawn at the real clock, the others at `now`.
    func render(_ name: String, _ state: TileState<SmallTile>, notices: [String] = []) throws {
        let entry = TaskTileEntry(date: state.isRunning ? Date() : now, state: state, notices: notices)
        try SnapshotRenderer.render(name, size: SnapshotRenderer.small) {
            SmallTaskTileView(entry: entry).background(SmallTaskTileView.Background(entry: entry))
        }
    }

    func testRunning() throws {
        try render("petit-en-cours", .loaded(running(othersDoing: 0)))
    }

    func testRunningWithAnotherTaskEnCours() throws {
        try render("petit-en-cours-plus-un", .loaded(running(othersDoing: 1)))
    }

    /// The band's first is paused: its worked time stands still beside the pause sign, with ▶.
    func testPausedStandsStill() throws {
        try render("petit-en-pause", .loaded(.enCours(task("Repasser les chemises", level: 3), chrono: .paused(workedMinutes: 65.5), othersDoing: 2)))
    }

    /// Her « Lessive », set `doing` by hand with no time entry: the band's « — », with ▶.
    func testHerLessiveStandsStill() throws {
        try render("petit-lessive-sans-chrono", .loaded(.enCours(task("Lessive", level: 4), chrono: .notStarted, othersDoing: 0)))
    }

    func testNextWithAnHour() throws {
        try render("petit-rien-en-cours", .loaded(.suggested(task("Appeler le plombier", level: 2), start: now.addingTimeInterval(30 * 60), daysLate: nil)))
    }

    /// « dans la journée », and « Choisir » at the tile's width.
    func testNextWithoutAnHour() throws {
        try render("petit-sans-heure", .loaded(.suggested(task("Renvoyer le colis", level: 3), start: nil, daysLate: nil)))
    }

    func testNextLate() throws {
        try render("petit-en-retard", .loaded(.suggested(task("Payer le loyer", level: 4), start: nil, daysLate: 3)))
    }

    func testTheListsFirstPage() throws {
        try render("petit-choisir-page-1", .loaded(.picking(PickerPage(herNext, page: 0))))
    }

    /// The third page of her eight: a long title ends in an ellipsis.
    func testALaterPageOfTheList() throws {
        try render("petit-choisir-page-3", .loaded(.picking(PickerPage(herNext, page: 2))))
    }

    /// A single task: no ▼, only ✕.
    func testAListOfOne() throws {
        try render("petit-choisir-seule", .loaded(.picking(PickerPage([task("Trier devant lit", level: 0)], page: 0))))
    }

    func testATapFailureKeepsTheButtons() throws {
        try render("petit-echec-tap", .loaded(running(othersDoing: 0)), notices: ["« Repasser les chemises » : Tâche introuvable"])
    }

    func testNothingLeftToSuggest() throws {
        try render("petit-rien-a-proposer", .loaded(.nothingToSuggest))
    }

    func testTheRedBanner() throws {
        try render("petit-erreur", .failed("La journée n’est pas à jour : ouvre Obsidian sur l’iPhone."))
    }
}

private extension TileState where Content == SmallTile {
    var isRunning: Bool {
        guard case .loaded(let tile) = self, case .enCours(_, .open, _) = tile else { return false }
        return true
    }
}
