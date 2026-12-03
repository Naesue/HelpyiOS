import AppIntents
import HelpyCore
import os
import SwiftUI
import WidgetKit

/// A task's title: a widget `Link`. The system opens the Helpy app with it, whatever its scheme,
/// and the app hands it to Obsidian at once (`TileLinkForwarding`). On her iPhone (iOS 27,
/// 2026-12-03) a `Button(intent: OpenURLIntent(url))` here received the tap and ran nothing.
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

/// The « + »'s trial of the system opening Obsidian with no Helpy app in between: an intent that
/// returns `OpenURLIntent` for the system to run next. Kept only if her iPhone opens Obsidian.
struct OpenInObsidianIntent: AppIntent {
    static let title: LocalizedStringResource = "Ouvrir dans Obsidian"
    static let isDiscoverable = false

    @Parameter(title: "Lien") var url: URL

    init() {}

    init(url: URL) {
        self.url = url
    }

    func perform() async throws -> some IntentResult & OpensIntent {
        HelpyLog.taps.log("open \(url.absoluteString, privacy: .public)")
        return .result(opensIntent: OpenURLIntent(url))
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

/// The small tile's list (« Choisir ») and her pick in it, kept in the app group (`TaskPick`).
/// None runs Helpy's actions, so each leaves the banner of a tap that failed: only a Helpy action
/// clears it. Each reads her day through `TaskVault.day(on:)`, so after midnight it works in the
/// new day, never in yesterday's list.
enum TaskPicking {
    static func change(_ action: String, _ edit: (TaskPick, HelpyDay) -> TaskPick) throws {
        HelpyLog.taps.log("\(action, privacy: .public)")
        let container = try SharedContainer.current()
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
        try TaskPicking.change("open the list") { pick, _ in pick.listing(page: 0) }
        return .result()
    }
}

/// ▼: the list's next page, the first again after the last. A ▼ drawn before the list closed (a
/// new day) leaves the tile as it now is.
struct NextPickerPageIntent: AppIntent {
    static let title: LocalizedStringResource = "Tâches suivantes"
    static let isDiscoverable = false

    func perform() async throws -> some IntentResult {
        try TaskPicking.change("next page") { pick, day in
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
        try TaskPicking.change("close the list") { pick, _ in pick.closingList }
        return .result()
    }
}

/// A title of the list: the list closes on that task, and its chrono starts (Helpy's `start`).
struct PickTaskIntent: AppIntent {
    static let title: LocalizedStringResource = "Démarrer cette tâche"
    static let isDiscoverable = false

    @Parameter(title: "Note") var path: String
    @Parameter(title: "Tâche") var taskName: String

    init() {}

    init(path: String, taskName: String) {
        self.path = path
        self.taskName = taskName
    }

    func perform() async throws -> some IntentResult {
        try TaskPicking.change("pick") { pick, _ in pick.picking(path) }
        try TaskTap.run("start", taskName) { try $0.start(path) }
        return .result()
    }
}
