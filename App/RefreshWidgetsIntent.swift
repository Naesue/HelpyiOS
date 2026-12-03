import AppIntents
import HelpyCore
import os
import WidgetKit

/// « Actualiser les widgets »: every Helpy tile loads her day again, without opening the app. Her
/// automation runs it when Obsidian closes, so a change made there shows on the tiles at once
/// instead of at their next hourly load.
struct RefreshWidgetsIntent: AppIntent {
    static let title: LocalizedStringResource = "Actualiser les widgets"
    static let openAppWhenRun = false

    func perform() async throws -> some IntentResult {
        HelpyLog.app.log("refresh the widgets")
        HelpyWidgetKind.reloadEvery { WidgetCenter.shared.reloadTimelines(ofKind: $0) }
        return .result()
    }
}

/// Offers « Actualiser les widgets » in Raccourcis, where her automation picks it.
struct HelpyShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: RefreshWidgetsIntent(), phrases: ["Actualiser les widgets de \(.applicationName)"],
                    shortTitle: "Actualiser les widgets", systemImageName: "arrow.clockwise")
    }
}
