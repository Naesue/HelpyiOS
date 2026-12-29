import SwiftUI
import XCTest

/// The large agenda tile, to hold against `#grand-agenda` of `maquette.html`, plus her real day's
/// shape of 2026-12-03 (nothing timed, four late, five without an hour), her day of 2026-12-13
/// (only tasks to continue), all three sections folding, an empty evening, a tap failure and the
/// red banner.
@MainActor
final class AgendaTileSnapshotTests: XCTestCase {
    /// The maquette's « maintenant », 16:00 today.
    let now = Calendar.current.date(bySettingHour: 16, minute: 0, second: 0, of: Date())!
    /// The maquette's sample calendar colour.
    let calendar = Color(hex: 0x039BE5)

    func task(_ name: String, level: Int) -> AgendaItem {
        .task(TileTask(name: name, path: "Tâches/\(name).md", level: level))
    }

    func row(_ name: String, level: Int, daysLate: Int? = nil) -> AgendaRow {
        AgendaRow(item: task(name, level: level), daysLate: daysLate)
    }

    func block(_ item: AgendaItem, _ start: Int, _ end: Int) -> AgendaBlock {
        AgendaBlock(item: item, start: start, end: end, column: 0, columnCount: 1)
    }

    func render(_ name: String, _ state: TileState<AgendaTile>, at date: Date? = nil, notices: [String] = []) throws {
        let entry = AgendaEntry(date: date ?? now, state: state, notices: notices)
        try SnapshotRenderer.render(name, size: SnapshotRenderer.large) {
            AgendaTileView(entry: entry).background(Palette.paper)
        }
    }

    func maquetteDay(crossedOut: String? = nil) -> AgendaTile {
        AgendaTile(
            refreshedAt: now.addingTimeInterval(-8 * 60),
            blocks: [
                block(.event(path: "Évènements/Dentiste.md", name: "Dentiste", colour: calendar), 15 * 60, 15 * 60 + 45),
                block(task("Appeler le plombier", level: 2), 16 * 60 + 30, 17 * 60 + 15),
                block(task("Arroser les plantes", level: 1), 17 * 60 + 30, 18 * 60 + 15),
                block(.event(path: "Évènements/Dîner chez Léa.md", name: "Dîner chez Léa", colour: calendar), 19 * 60 + 30, 21 * 60),
            ],
            late: [row("Payer le loyer", level: 4, daysLate: 3), row("Prendre rendez-vous chez l’ophtalmo", level: 2, daysLate: 2)],
            noHour: [
                row("Renvoyer le colis", level: 3), row("Trier les photos de vacances", level: 1), row("Réparer le store", level: 2),
                row("Laver la voiture", level: 0), row("Rappeler la banque", level: 3),
            ],
            continuing: [],
            crossedOut: crossedOut)
    }

    func testTheMaquettesDay() throws {
        try render("grand-agenda", .loaded(maquetteDay()))
    }

    /// Right after a done: the ticked row and block crossed out, a moment before they leave.
    func testATickedTaskIsCrossedOut() throws {
        try render("grand-agenda-cochee", .loaded(maquetteDay(crossedOut: "Tâches/Trier les photos de vacances.md")))
        try render("grand-agenda-cochee-bloc", .loaded(maquetteDay(crossedOut: "Tâches/Appeler le plombier.md")))
    }

    /// Her day of 2026-12-03 in the morning: an empty timeline beside nine rows, one an all-day event.
    func testHerRealDayWithNothingTimed() throws {
        let morning = Calendar.current.date(bySettingHour: 9, minute: 10, second: 0, of: now)!
        let day = AgendaTile(
            refreshedAt: morning.addingTimeInterval(-25 * 60),
            blocks: [],
            late: [row("Trier devant lit", level: 0, daysLate: 12), row("Renouveler l’ordonnance", level: 3, daysLate: 4),
                   row("Répondre à la mairie", level: 2, daysLate: 2), row("Ranger le bureau", level: 1, daysLate: 1)],
            noHour: [AgendaRow(item: .event(path: "Évènements/Anniversaire de Léa.md", name: "Anniversaire de Léa", colour: calendar), daysLate: nil),
                     row("Faire les courses", level: 2), row("Appeler maman", level: 4), row("Lessive", level: 0), row("Lire", level: 1)],
            continuing: [],
            crossedOut: nil)
        try render("grand-agenda-vraie-journee", .loaded(day), at: morning)
    }

    /// One-line titles take less room than two-line ones, so the column shows more rows before « N de plus ».
    func testShortTitlesFillTheColumn() throws {
        let titles = ["Lire", "Arroser", "Payer le loyer", "Faire le lit", "Sortir le linge", "Appeler maman", "Ranger le sac"]
        let day = AgendaTile(
            refreshedAt: now, blocks: [],
            late: [row("Lessive", level: 2, daysLate: 2), row("Courses", level: 1, daysLate: 1)],
            noHour: titles.map { row($0, level: 1) }, continuing: [], crossedOut: nil)
        try render("grand-agenda-titres-courts", .loaded(day))
    }

    /// 23:30: the window stops at midnight, nothing is left.
    func testAnEmptyEvening() throws {
        let evening = Calendar.current.date(bySettingHour: 23, minute: 30, second: 0, of: now)!
        try render("grand-agenda-vide", .loaded(AgendaTile(refreshedAt: evening, blocks: [], late: [], noHour: [], continuing: [], crossedOut: nil)), at: evening)
    }

    /// Two blocks that overlap share the width, in the columns Helpy gave them.
    func testOverlappingBlocksAndATapFailure() throws {
        let day = AgendaTile(
            refreshedAt: now,
            blocks: [AgendaBlock(item: task("Appeler le plombier", level: 2), start: 16 * 60 + 30, end: 17 * 60 + 30, column: 0, columnCount: 2),
                     AgendaBlock(item: .event(path: "Évènements/Réunion parents.md", name: "Réunion parents", colour: calendar), start: 17 * 60, end: 18 * 60, column: 1, columnCount: 2)],
            late: [], noHour: [row("Renvoyer le colis", level: 3)], continuing: [], crossedOut: nil)
        try render("grand-agenda-echec-tap", .loaded(day), notices: ["« Renvoyer le colis » : Tâche introuvable"])
    }

    /// Her day of 2026-12-13 at 15:55: nothing timed, late or without an hour, six tasks to continue.
    func testOnlyTasksToContinue() throws {
        let afternoon = Calendar.current.date(bySettingHour: 15, minute: 55, second: 0, of: now)!
        let day = AgendaTile(
            refreshedAt: afternoon, blocks: [], late: [], noHour: [],
            continuing: [row("Choisir les cadeaux de Noël", level: 4), row("Préparer le dossier de la caf", level: 4),
                         row("Réserver le train", level: 3), row("Écrire à la propriétaire", level: 3),
                         row("Finir le tricot", level: 3), row("Rappeler la mutuelle", level: 3)],
            crossedOut: nil)
        try render("grand-agenda-continuer", .loaded(day), at: afternoon)
    }

    /// Late, without an hour and to continue, more than the column holds: « Continuer » folds into « N de plus » first.
    func testAllThreeSectionsFold() throws {
        let day = AgendaTile(
            refreshedAt: now, blocks: [],
            late: [row("Payer le loyer", level: 4, daysLate: 3), row("Courses", level: 1, daysLate: 1)],
            noHour: [row("Lessive", level: 0), row("Appeler maman", level: 2)],
            continuing: [row("Choisir les cadeaux de Noël", level: 4), row("Réserver le train", level: 3), row("Finir le tricot", level: 3),
                         row("Trier les papiers", level: 2), row("Rappeler la mutuelle", level: 1)],
            crossedOut: nil)
        try render("grand-agenda-trois-sections", .loaded(day))
    }

    func testTheRedBanner() throws {
        try render("grand-agenda-erreur", .failed("Helpy a republié la journée, mais pas à la date de l’iPhone."))
    }
}
