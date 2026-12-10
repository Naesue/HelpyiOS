import HelpyCore
import SwiftUI
import XCTest

/// The habit grid with every mark side by side: none, a count, Anki's half day, and done.
@MainActor
final class HabitGridSnapshotTests: XCTestCase {
    func habit(_ name: String, _ icon: String, goal: Int, done: Double) throws -> HabitProgress {
        let json = #"{"name": "\#(name)", "icon": "\#(icon)", "count": \#(goal)}"#
        return HabitProgress(definition: try JSONDecoder().decode(HabitDefinition.self, from: Data(json.utf8)), done: done)
    }

    func testEveryMark() throws {
        let progress = [
            try habit("dents", "🪥", goal: 2, done: 1),
            try habit("skincare", "🧴", goal: 2, done: 0),
            try habit("exercice", "🏃🏻‍♀️", goal: 2, done: 0),
            try habit("anki", "🇰🇷", goal: 1, done: 0.5),
            try habit("huile_poisson", "🐟", goal: 1, done: 1),
        ]
        let entry = HabitEntry(date: Date(), state: .loaded(HabitTile.ordered(progress)), notices: [])
        try SnapshotRenderer.render("habitudes", size: SnapshotRenderer.medium) {
            HabitWidgetView(entry: entry).background(Palette.background)
        }
    }
}
