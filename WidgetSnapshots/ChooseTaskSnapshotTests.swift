import HelpyCore
import SwiftUI
import XCTest

/// The app's « Choisir une tâche », to hold against the approved page « Choisir · app »: her list
/// of 2026-12-03 under « Chercher colis » running, then the notice after a tap on « Lessive ».
@MainActor
final class ChooseTaskSnapshotTests: XCTestCase {
    static let phone = CGSize(width: 390, height: 844)

    /// Helpy's `importance-<n>.svg` of 2026-12-03; the app reads them from the vault.
    let faceSVGs = [
        #"<svg width="24" height="24" viewBox="0 0 24 24" fill="none" xmlns="http://www.w3.org/2000/svg"><circle cx="7" cy="10" r="1.5" fill="currentColor"/><circle cx="17" cy="10" r="1.5" fill="currentColor"/><path d="M8 16.5 L16 16.5" fill="none" stroke="currentColor" stroke-width="2.1" stroke-linecap="round" stroke-linejoin="round"/></svg>"#,
        #"<svg width="24" height="24" viewBox="0 0 24 24" fill="none" xmlns="http://www.w3.org/2000/svg"><path d="M5 10 L9 10" fill="none" stroke="currentColor" stroke-width="2.1" stroke-linecap="round" stroke-linejoin="round"/><path d="M15 10 L19 10" fill="none" stroke="currentColor" stroke-width="2.1" stroke-linecap="round" stroke-linejoin="round"/><path d="M8 16.5 L16 16.5" fill="none" stroke="currentColor" stroke-width="2.1" stroke-linecap="round" stroke-linejoin="round"/></svg>"#,
        #"<svg width="24" height="24" viewBox="0 0 24 24" fill="none" xmlns="http://www.w3.org/2000/svg"><circle cx="7" cy="9.5" r="1.5" fill="currentColor"/><circle cx="17" cy="9.5" r="1.5" fill="currentColor"/><path d="M8 15.2 Q12 19 16 15.2" fill="none" stroke="currentColor" stroke-width="2.1" stroke-linecap="round" stroke-linejoin="round"/></svg>"#,
        #"<svg width="24" height="24" viewBox="0 0 24 24" fill="none" xmlns="http://www.w3.org/2000/svg"><circle cx="6.8" cy="9.8" r="1.7" fill="currentColor"/><path d="M16.4 10 L20 9.5" fill="none" stroke="currentColor" stroke-width="2.1" stroke-linecap="round" stroke-linejoin="round"/><path d="M7.6 14.8 Q11.8 21 16.4 14.4" fill="none" stroke="currentColor" stroke-width="2.1" stroke-linecap="round" stroke-linejoin="round"/></svg>"#,
        #"<svg width="24" height="24" viewBox="0 0 24 24" fill="none" xmlns="http://www.w3.org/2000/svg"><path d="M4.8 8.8 L8.8 9.4" fill="none" stroke="currentColor" stroke-width="2.1" stroke-linecap="round" stroke-linejoin="round"/><path d="M19.2 8.8 L15.2 9.4" fill="none" stroke="currentColor" stroke-width="2.1" stroke-linecap="round" stroke-linejoin="round"/><path d="M8.5 17.8 Q12 14.8 15.5 17.8" fill="none" stroke="currentColor" stroke-width="2.1" stroke-linecap="round" stroke-linejoin="round"/></svg>"#,
    ]

    func task(_ name: String, level: Int) throws -> ChooseTask {
        ChooseTask(path: "Tâches/\(name).md", name: name, level: level, face: try HelpyFace(svg: faceSVGs[level], source: "importance-\(level).svg"))
    }

    func row(_ name: String, level: Int, _ pills: [DrawnPill] = []) throws -> ChooseLine {
        .row(try task(name, level: level), pills: pills)
    }

    func pill(_ icon: String, _ label: String, _ tone: Palette.Pill.Tone) -> DrawnPill {
        DrawnPill(icon: icon, label: label, tone: tone)
    }

    var herList: ChooseTaskList {
        get throws {
            ChooseTaskList(
                dayTitle: "jeudi 3 décembre", refreshedAt: Calendar.current.date(bySettingHour: 14, minute: 57, second: 0, of: Date())!,
                band: [BandTask(task: try task("Chercher colis", level: 2), chrono: .open(openStart: Date().addingTimeInterval(-(12 * 60 + 15)), closedTotalMs: 0))],
                lines: [
                    .section(.late), .lateBlock("hier"),
                    try row("Lessive", level: 4), try row("Trier devant lit", level: 3),
                    .section(.today),
                    try row("Ranger autour lit", level: 3, [pill("calendar", "09h00", Palette.Pill.fresh)]),
                    try row("Ajouter custom icones sur iPad", level: 1, [pill("calendar", "22h00", Palette.Pill.fresh)]),
                    .section(.continuing),
                    try row("Voiture fonctionnelle", level: 3, [pill("deskclock.fill", "4 jours", Palette.Pill.cool)]),
                    try row("Trouver cadeaux", level: 3, [pill("deskclock.fill", "12 jours", Palette.Pill.frost)]),
                    try row("Faire pour Noël jeux-vidéo", level: 3, [pill("deskclock.fill", "16 jours", Palette.Pill.frost)]),
                ])
        }
    }

    func render(_ name: String, busyPath: String? = nil, started: String? = nil) throws {
        let list = try herList
        try SnapshotRenderer.render(name, size: Self.phone) {
            ChooseTaskView(list: list, busyPath: busyPath, start: { _ in }, stop: { _ in })
                .padding(.top, 58)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                .background(Palette.paper)
                .overlay(alignment: .bottom) {
                    if let started { StartedNotice(name: started).padding(.horizontal, 12).padding(.bottom, 34) }
                }
        }
    }

    func testHerList() throws {
        try render("choisir-app")
    }

    /// Helpy runs her tap on « Lessive »: its ▶ spins.
    func testATapRunning() throws {
        try render("choisir-app-tap", busyPath: "Tâches/Lessive.md")
    }

    func testTheNoticeAfterATap() throws {
        try render("choisir-app-lance", started: "Lessive")
    }
}
