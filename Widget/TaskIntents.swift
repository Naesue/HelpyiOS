import AppIntents
import HelpyCore
import SwiftUI
import WidgetKit

/// A task's title, or the « + »: the system opens the `obsidian://` link itself. A widget `Link`
/// or `widgetURL` only reaches the widget's own app, which opened first and then Obsidian.
struct ObsidianButton<Label: View>: View {
    let url: URL
    @ViewBuilder let label: () -> Label

    var body: some View {
        Button(intent: OpenURLIntent(url)) { label() }.buttonStyle(.plain)
    }
}

/// The task tiles' taps. Each runs inside the widget: Helpy's own action over the vault, then
/// Helpy's refresh (`TaskVault`), and the tiles redraw from what Helpy published. A failure is
/// kept for the tile's red banner, since an intent's own error never reaches the home screen.
enum TaskTap {
    static let kinds = [SmallTaskWidget.kind, AgendaWidget.kind]

    static func run(_ name: String, _ work: (TaskVault) throws -> Void) throws {
        let container = try SharedContainer.current()
        try container.recordTaskTap(of: name) { try container.withTaskVault(work) }
        reloadTiles()
    }

    static func reloadTiles() {
        for kind in kinds { WidgetCenter.shared.reloadTimelines(ofKind: kind) }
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
        try TaskTap.run(taskName) { try $0.start(path) }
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
        try TaskTap.run(taskName) { try $0.stop(path) }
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
        try TaskTap.run(taskName) { try $0.complete(path) }
        return .result()
    }
}

/// « Autre tâche »: the small tile shows the next task of Helpy's list, in place. It runs none of
/// Helpy's actions, so it leaves the banner of a tap that failed: only a Helpy action clears it.
struct NextSuggestionIntent: AppIntent {
    static let title: LocalizedStringResource = "Autre tâche"
    static let isDiscoverable = false

    func perform() async throws -> some IntentResult {
        let container = try SharedContainer.current()
        defer { TaskTap.reloadTiles() }
        try container.withTaskVault { try container.showNextSuggestion(in: $0.day()) }
        return .result()
    }
}
