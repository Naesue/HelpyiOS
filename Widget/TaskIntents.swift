import AppIntents
import HelpyCore
import WidgetKit

/// The task tiles' taps. Each runs inside the widget: Helpy's own action over the vault, then
/// Helpy's refresh (`TaskVault`), and the tiles redraw from what Helpy published. A failure is
/// kept for the tile's red banner, since an intent's own error never reaches the home screen.
enum TaskTap {
    static let kinds = [SmallTaskWidget.kind, AgendaWidget.kind]

    static func run(_ name: String, _ work: (SharedContainer, TaskVault) throws -> Void) throws {
        let container = try SharedContainer.current()
        try container.recordTaskTap(of: name) { try container.withTaskVault { try work(container, $0) } }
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
        try TaskTap.run(taskName) { _ = try $1.start(path) }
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
        try TaskTap.run(taskName) { _ = try $1.stop(path) }
        return .result()
    }
}

/// Ring or check: the task is done, and kept for the agenda tile to cross out.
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
        try TaskTap.run(taskName) { container, vault in try container.rememberFinished(vault.finish(path)) }
        return .result()
    }
}

/// « Autre tâche »: the small tile shows the next task of Helpy's list, in place.
struct NextSuggestionIntent: AppIntent {
    static let title: LocalizedStringResource = "Autre tâche"
    static let isDiscoverable = false

    func perform() async throws -> some IntentResult {
        try TaskTap.run("Autre tâche") { container, vault in try container.showNextSuggestion(in: vault.day(on: Date())) }
        return .result()
    }
}
