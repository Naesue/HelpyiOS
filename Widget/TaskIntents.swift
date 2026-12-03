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

/// The small tile's list (« Choisir ») and her pick in it, kept in the app group (`TaskPick`).
/// None runs Helpy's actions, so each leaves the banner of a tap that failed: only a Helpy action
/// clears it. Each reads her day through `TaskVault.day(on:)`, so after midnight it works in the
/// new day, never in yesterday's list.
enum TaskPicking {
    static func change(_ edit: (TaskPick, HelpyDay) -> TaskPick) throws {
        let container = try SharedContainer.current()
        defer { WidgetCenter.shared.reloadTimelines(ofKind: SmallTaskWidget.kind) }
        try container.withTaskVault { vault in
            let day = try vault.day(on: Date())
            try container.changeTaskPick(for: day) { edit($0, day) }
        }
    }
}

/// « Choisir »: the small tile lists `day.next` from its first page.
struct OpenPickerIntent: AppIntent {
    static let title: LocalizedStringResource = "Choisir une tâche"
    static let isDiscoverable = false

    func perform() async throws -> some IntentResult {
        try TaskPicking.change { pick, _ in pick.listing(page: 0) }
        return .result()
    }
}

/// ▼: the list's next page, the first again after the last. A ▼ drawn before the list closed (a
/// new day) leaves the tile as it now is.
struct NextPickerPageIntent: AppIntent {
    static let title: LocalizedStringResource = "Tâches suivantes"
    static let isDiscoverable = false

    func perform() async throws -> some IntentResult {
        try TaskPicking.change { pick, day in
            guard let page = pick.page else { return pick }
            return pick.listing(page: PickerPage.after(page, count: day.next.count))
        }
        return .result()
    }
}

/// ✕: back to the tile's task, her pick kept.
struct ClosePickerIntent: AppIntent {
    static let title: LocalizedStringResource = "Fermer la liste"
    static let isDiscoverable = false

    func perform() async throws -> some IntentResult {
        try TaskPicking.change { pick, _ in pick.closingList }
        return .result()
    }
}

/// A title of the list: that task becomes the tile's, and the list closes.
struct PickTaskIntent: AppIntent {
    static let title: LocalizedStringResource = "Choisir cette tâche"
    static let isDiscoverable = false

    @Parameter(title: "Note") var path: String

    init() {}

    init(path: String) {
        self.path = path
    }

    func perform() async throws -> some IntentResult {
        try TaskPicking.change { pick, _ in pick.picking(path) }
        return .result()
    }
}
