import SwiftUI
import XCTest

/// The large agenda tile, to hold against `#grand-agenda` of `maquette.html`, plus her real day of
/// 2026-12-03, « Continuer » with a missed task in place, an empty evening, a tap failure and the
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

    func event(_ name: String) -> AgendaItem {
        .event(path: "Calendrier/\(name).md", name: name, colour: calendar)
    }

    func row(_ name: String, level: Int, _ note: RowNote? = nil) -> AgendaRow {
        AgendaRow(item: task(name, level: level), note: note)
    }

    func block(_ item: AgendaItem, _ start: Int, _ end: Int, lateAt: Int? = nil) -> AgendaBlock {
        AgendaBlock(item: item, start: start, end: end, labelStart: start, labelEnd: end, column: 0, columnCount: 1, lateAt: lateAt)
    }

    func day(refreshedAt: Date, blocks: [AgendaBlock], late: [AgendaRow] = [], today: [AgendaRow] = [], continuing: [AgendaRow] = [],
             running: Set<String> = []) -> AgendaTile {
        AgendaTile(refreshedAt: refreshedAt, blocks: blocks, sections: [.late(late), .today(today), .continuing(continuing)], running: running)
    }

    func render(_ name: String, _ state: TileState<AgendaTile>, at date: Date? = nil, notices: [String] = []) throws {
        let entry = AgendaEntry(date: date ?? now, state: state, notices: notices)
        try SnapshotRenderer.render(name, size: SnapshotRenderer.large) {
            AgendaTileView(entry: entry).background(Palette.paper)
        }
    }

    var maquetteDay: AgendaTile {
        day(refreshedAt: now.addingTimeInterval(-8 * 60),
            blocks: [
                block(event("Dentiste"), 15 * 60, 15 * 60 + 45),
                block(task("Appeler le plombier", level: 2), 16 * 60 + 30, 17 * 60 + 15),
                block(task("Arroser les plantes", level: 1), 17 * 60 + 30, 18 * 60 + 15),
                block(event("Dîner chez Léa"), 19 * 60 + 30, 21 * 60),
            ],
            late: [row("Payer le loyer", level: 4, .daysLate(3)), row("Prendre rendez-vous chez l’ophtalmo", level: 2, .daysLate(2))],
            today: [
                row("Renvoyer le colis", level: 3), row("Trier les photos de vacances", level: 1), row("Réparer le store", level: 2),
                row("Laver la voiture", level: 0), row("Rappeler la banque", level: 3),
            ])
    }

    func testTheMaquettesDay() throws {
        try render("grand-agenda", .loaded(maquetteDay))
    }

    /// Her day of 2026-12-03 at 12:30, names as Helpy published them: the window starts at 11:30,
    /// so her two tasks of 9:00 and 10:00 gather above it, missed. « Lessive » is « en cours »
    /// without a chrono, so it keeps ▶. « Faire les courses » stands in for her second task of
    /// the day, which Helpy no longer lists.
    func testHerRealDay() throws {
        let noon = Calendar.current.date(bySettingHour: 12, minute: 30, second: 0, of: now)!
        let blocks = [
            AgendaBlock(item: task("Ranger autour lit", level: 3), start: 9 * 60, end: 11 * 60, labelStart: 9 * 60, labelEnd: 11 * 60,
                        column: 0, columnCount: 2, lateAt: 9 * 60),
            AgendaBlock(item: task("Chercher colis", level: 2), start: 10 * 60, end: 10 * 60 + 30, labelStart: 10 * 60, labelEnd: 10 * 60 + 30,
                        column: 1, columnCount: 2, lateAt: 10 * 60),
        ]
        let tile = day(refreshedAt: noon.addingTimeInterval(-18 * 60), blocks: blocks,
                       late: [row("Lessive", level: 4, .daysLate(1)), row("Trier devant lit", level: 3, .daysLate(1))],
                       today: [row("Ajouter custom icones sur iPad [yo](shortcuts://run-shortcut?name=MinuteurFlex&input=10)", level: 1),
                               row("Faire les courses", level: 2)],
                       continuing: [row("Voiture fonctionnelle", level: 3, .during(label: "4 jours", tone: Palette.Pill.cool)),
                                    row("Trouver cadeaux", level: 3, .during(label: "12 jours", tone: Palette.Pill.frost)),
                                    row("Faire pour Noël jeux-vidéo", level: 3, .during(label: "16 jours", tone: Palette.Pill.frost))])
        try render("grand-agenda-vraie-journee", .loaded(tile), at: noon)
    }

    /// 16:00: a task missed at 15:15 is drawn in place, reddish; « Continuer » shows each deadline
    /// as her task row's pill words it; « Payer le loyer » runs, so its row has no ▶.
    func testContinuingAMissedTaskInPlaceAndARunningRow() throws {
        let tile = day(refreshedAt: now,
                       blocks: [block(task("Appeler le plombier", level: 2), 15 * 60 + 15, 15 * 60 + 45, lateAt: 15 * 60 + 15),
                                block(task("Arroser les plantes", level: 1), 17 * 60 + 30, 18 * 60 + 15, lateAt: 17 * 60 + 30),
                                block(event("Dîner chez Léa"), 19 * 60 + 30, 21 * 60)],
                       late: [row("Payer le loyer", level: 4, .daysLate(3)), row("Prendre rendez-vous chez l’ophtalmo", level: 2, .daysLate(2))],
                       continuing: [row("Voiture fonctionnelle", level: 3, .during(label: "4 jours", tone: Palette.Pill.cool)),
                                    row("Trouver cadeaux", level: 3, .during(label: "Dernier jour", tone: Palette.Pill.fresh))],
                       running: ["Tâches/Payer le loyer.md"])
        try render("grand-agenda-continuer-manquee", .loaded(tile))
    }

    /// 16:40: the window starts at 15:40, so 15h is gone; the evening's tasks fold into one card.
    func testTasksAfterTheWindowFoldIntoACard() throws {
        let later = Calendar.current.date(bySettingHour: 16, minute: 40, second: 0, of: now)!
        let tile = day(refreshedAt: later,
                       blocks: [block(task("Appeler le plombier", level: 2), 17 * 60, 17 * 60 + 45),
                                block(task("Arroser les plantes", level: 1), 22 * 60 + 40, 23 * 60 + 5),
                                block(event("Concert"), 23 * 60, 23 * 60 + 30),
                                block(task("Préparer le sac", level: 3), 23 * 60 + 15, 23 * 60 + 40)],
                       today: [row("Renvoyer le colis", level: 3)])
        try render("grand-agenda-plus-tard", .loaded(tile), at: later)
    }

    /// 23:30: the window starts at 22:30 and runs into tomorrow's empty hours.
    func testAnEmptyEvening() throws {
        let evening = Calendar.current.date(bySettingHour: 23, minute: 30, second: 0, of: now)!
        try render("grand-agenda-vide", .loaded(day(refreshedAt: evening, blocks: [])), at: evening)
    }

    /// Two blocks that overlap share the width, in the columns Helpy gave them.
    func testOverlappingBlocksAndATapFailure() throws {
        let tile = day(refreshedAt: now,
                       blocks: [AgendaBlock(item: task("Appeler le plombier", level: 2), start: 16 * 60 + 30, end: 17 * 60 + 30, labelStart: 16 * 60 + 30,
                                            labelEnd: 17 * 60 + 30, column: 0, columnCount: 2, lateAt: 16 * 60 + 30),
                                AgendaBlock(item: event("Réunion parents"), start: 17 * 60, end: 18 * 60, labelStart: 17 * 60,
                                            labelEnd: 18 * 60, column: 1, columnCount: 2, lateAt: nil)],
                       today: [row("Renvoyer le colis", level: 3)])
        try render("grand-agenda-echec-tap", .loaded(tile), notices: ["« Renvoyer le colis » : Tâche introuvable"])
    }

    func testTheRedBanner() throws {
        try render("grand-agenda-erreur", .failed("La journée n’est pas à jour : ouvre Obsidian sur l’iPhone."))
    }
}
