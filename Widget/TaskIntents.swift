import AppIntents
import HelpyCore
import os
import SwiftUI
import WidgetKit

/// A task's title or the « + »: a widget `Link`. The system opens the Helpy app with it, whatever
/// its scheme, and the app hands it to Obsidian at once (`VaultScreenModel.openFromTile`). On her
/// iPhone (iOS 27, 2026-12-03) neither `Button(intent: OpenURLIntent(url))` nor an intent that
/// returns `OpenURLIntent` opened anything: both ran, and iOS opened no app.
struct ObsidianButton<Label: View>: View {
    let url: URL
    @ViewBuilder let label: () -> Label

    var body: some View {
        Link(destination: url) { label() }
    }
}

/// The task tiles' taps. Each runs inside the widget: Helpy's own action over the vault, then
/// Helpy's refresh (`TaskVault`). Once it returns, WidgetKit reloads every tile of the tapped
/// kind (`TaskWidget`), so both task tiles redraw from what Helpy published. A failure is kept for
/// the tile's red banner, since an intent's own error never reaches the home screen, and logged
/// (`HelpyLog.taps`) for `scripts/phone-log.sh`.
enum TaskTap {
    static func run(_ action: String, _ name: String, _ work: (TaskVault) throws -> Void) throws {
        HelpyLog.taps.log("\(action, privacy: .public) « \(name, privacy: .public) »")
        let container = try SharedContainer.current()
        try container.recordTaskTap(of: name) { try container.withTaskVault(work) }
    }
}

/// Triangle: the task's chrono starts (« en cours »).
struct StartTaskIntent: AppIntent {
    static let title: LocalizedStringResource = "Démarrer une tâche"
    static let isDiscoverable = false

    @Parameter(title: "Note") var path: String
    @Parameter(title: "Tâche") var taskName: String

    init() {}

    init(path: String, taskName: String) {
        self.path = path
        self.taskName = taskName
    }

    func perform() async throws -> some IntentResult {
        try TaskTap.run("start", taskName) { try $0.start(path) }
        return .result()
    }
}

/// Square: the running chrono stops; the task stays open.
struct StopTaskIntent: AppIntent {
    static let title: LocalizedStringResource = "Arrêter le chrono"
    static let isDiscoverable = false

    @Parameter(title: "Note") var path: String
    @Parameter(title: "Tâche") var taskName: String

    init() {}

    init(path: String, taskName: String) {
        self.path = path
        self.taskName = taskName
    }

    func perform() async throws -> some IntentResult {
        try TaskTap.run("stop", taskName) { try $0.stop(path) }
        return .result()
    }
}

/// Ring or check: the task is done.
struct CompleteTaskIntent: AppIntent {
    static let title: LocalizedStringResource = "Terminer une tâche"
    static let isDiscoverable = false

    @Parameter(title: "Note") var path: String
    @Parameter(title: "Tâche") var taskName: String

    init() {}

    init(path: String, taskName: String) {
        self.path = path
        self.taskName = taskName
    }

    func perform() async throws -> some IntentResult {
        try TaskTap.run("done", taskName) { try $0.complete(path) }
        return .result()
    }
}
