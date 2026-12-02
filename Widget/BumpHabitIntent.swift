import AppIntents
import HelpyCore

/// A tap on a habit tile: runs inside the widget, writes the daily note, and lets
/// WidgetKit redraw the tile. A failure is kept for the widget's red banner, since an
/// intent's own error never reaches the home screen.
struct BumpHabitIntent: AppIntent {
    static let title: LocalizedStringResource = "Cocher une habitude"
    static let isDiscoverable = false

    @Parameter(title: "Habitude")
    var habitName: String

    init() {}

    init(habitName: String) {
        self.habitName = habitName
    }

    func perform() async throws -> some IntentResult {
        let container = try SharedContainer.current()
        try container.recordTap(of: habitName) {
            _ = try container.withVault { try $0.bump(habitName, at: Date()) }
        }
        return .result()
    }
}
