import SwiftUI
import XCTest

/// The large agenda tile, to hold against `#grand-agenda` of `maquette.html`, plus her real day's
/// shape of 2026-12-03 (nothing timed, four late, five without an hour), an empty evening, a tap
/// failure and the red banner.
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
        AgendaBlock(item: item, start: start, end: end, labelStart: start, labelEnd: end, column: 0, columnCount: 1)
    }

    func render(_ name: String, _ state: TileState<AgendaTile>, at date: Date? = nil, notices: [String] = []) throws {
        let entry = AgendaEntry(date: date ?? now, state: state, notices: notices)
        try SnapshotRenderer.render(name, size: SnapshotRenderer.large) {
            AgendaTileView(entry: entry).background(Palette.paper)
        }
    }

    var maquetteDay: AgendaTile {
        AgendaTile(
            refreshedAt: now.addingTimeInterval(-8 * 60),
            blocks: [
                block(.event(name: "Dentiste", colour: calendar), 15 * 60, 15 * 60 + 45),
                block(task("Appeler le plombier", level: 2), 16 * 60 + 30, 17 * 60 + 15),
                block(task("Arroser les plantes", level: 1), 17 * 60 + 30, 18 * 60 + 15),
                block(.event(name: "Dîner chez Léa", colour: calendar), 19 * 60 + 30, 21 * 60),
            ],
            late: [row("Payer le loyer", level: 4, daysLate: 3), row("Prendre rendez-vous chez l’ophtalmo", level: 2, daysLate: 2)],
            noHour: [
                row("Renvoyer le colis", level: 3), row("Trier les photos de vacances", level: 1), row("Réparer le store", level: 2),
                row("Laver la voiture", level: 0), row("Rappeler la banque", level: 3),
            ])
    }

    func testTheMaquettesDay() throws {
        try render("grand-agenda", .loaded(maquetteDay))
    }

    /// Her day of 2026-12-03 in the morning: an empty timeline beside nine rows, one an all-day event.
    func testHerRealDayWithNothingTimed() throws {
        let morning = Calendar.current.date(bySettingHour: 9, minute: 10, second: 0, of: now)!
        let day = AgendaTile(
            refreshedAt: morning.addingTimeInterval(-25 * 60),
            blocks: [],
            late: [row("Trier devant lit", level: 0, daysLate: 12), row("Renouveler l’ordonnance", level: 3, daysLate: 4),
                   row("Répondre à la mairie", level: 2, daysLate: 2), row("Ranger le bureau", level: 1, daysLate: 1)],
            noHour: [AgendaRow(item: .event(name: "Anniversaire de Léa", colour: calendar), daysLate: nil),
                     row("Faire les courses", level: 2), row("Appeler maman", level: 4), row("Lessive", level: 0), row("Lire", level: 1)])
        try render("grand-agenda-vraie-journee", .loaded(day), at: morning)
    }

    /// 16:40: the window starts at 15:40, so 15h is gone; the evening's tasks fold into one card.
    func testTasksAfterTheWindowFoldIntoACard() throws {
        let later = Calendar.current.date(bySettingHour: 16, minute: 40, second: 0, of: now)!
        let day = AgendaTile(
            refreshedAt: later,
            blocks: [block(task("Appeler le plombier", level: 2), 17 * 60, 17 * 60 + 45),
                     block(task("Arroser les plantes", level: 1), 22 * 60 + 40, 23 * 60 + 5),
                     block(.event(name: "Concert", colour: calendar), 23 * 60, 23 * 60 + 30),
                     block(task("Préparer le sac", level: 3), 23 * 60 + 15, 23 * 60 + 40)],
            late: [], noHour: [row("Renvoyer le colis", level: 3)])
        try render("grand-agenda-plus-tard", .loaded(day), at: later)
    }

    /// 23:30: the window starts at 22:30 and runs into tomorrow's empty hours.
    func testAnEmptyEvening() throws {
        let evening = Calendar.current.date(bySettingHour: 23, minute: 30, second: 0, of: now)!
        try render("grand-agenda-vide", .loaded(AgendaTile(refreshedAt: evening, blocks: [], late: [], noHour: [])), at: evening)
    }

    /// Two blocks that overlap share the width, in the columns Helpy gave them.
    func testOverlappingBlocksAndATapFailure() throws {
        let day = AgendaTile(
            refreshedAt: now,
            blocks: [AgendaBlock(item: task("Appeler le plombier", level: 2), start: 16 * 60 + 30, end: 17 * 60 + 30, labelStart: 16 * 60 + 30,
                                 labelEnd: 17 * 60 + 30, column: 0, columnCount: 2),
                     AgendaBlock(item: .event(name: "Réunion parents", colour: calendar), start: 17 * 60, end: 18 * 60, labelStart: 17 * 60,
                                 labelEnd: 18 * 60, column: 1, columnCount: 2)],
            late: [], noHour: [row("Renvoyer le colis", level: 3)])
        try render("grand-agenda-echec-tap", .loaded(day), notices: ["« Renvoyer le colis » : Tâche introuvable"])
    }

    func testTheRedBanner() throws {
        try render("grand-agenda-erreur", .failed("La journée n’est pas à jour : ouvre Obsidian sur l’iPhone."))
    }
}
