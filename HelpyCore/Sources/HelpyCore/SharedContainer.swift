import Foundation

/// The app-group folder the app and its widget share: it holds the vault bookmark, the last
/// habit and task tap failures, the task suggestion the small tile shows, the task a tap just
/// finished, and Helpy's parsed frontmatter (`FrontmatterCache`).
///
/// iloader adds the team ID to the app's bundle ID, gives the widgets the same ID plus
/// `.widgets`, and creates one group named `group.<app bundle ID>` for both.
public struct SharedContainer {
    static let widgetSuffix = ".widgets"

    let url: URL

    public static func current(bundle: Bundle = .main) throws -> SharedContainer {
        let groupID = "group." + appBundleID(from: bundle.bundleIdentifier ?? "")
        guard let url = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: groupID) else {
            throw HelpyError.appGroupUnavailable(groupID)
        }
        return SharedContainer(url: url)
    }

    static func appBundleID(from bundleID: String) -> String {
        bundleID.hasSuffix(widgetSuffix) ? String(bundleID.dropLast(widgetSuffix.count)) : bundleID
    }

    var bookmarkURL: URL { url.appendingPathComponent("vault.bookmark") }
    var tapFailureURL: URL { url.appendingPathComponent("last-tap-failure.txt") }
    var taskTapFailureURL: URL { url.appendingPathComponent("last-task-tap-failure.txt") }
    var suggestionURL: URL { url.appendingPathComponent("task-suggestion.json") }
    var finishedTaskURL: URL { url.appendingPathComponent("finished-task.json") }

    /// Remembers the folder the person picked, once it is known to be Helpy's vault.
    public func rememberVault(_ folder: URL) throws {
        try Self.withAccess(to: folder) { root in
            guard HabitVault(root: root).isHelpyVault else {
                throw HelpyError.notHelpyVault("\(root.lastPathComponent)/\(HabitVault.sidecarPath)")
            }
            try root.bookmarkData().write(to: bookmarkURL, options: .atomic)
        }
    }

    /// Runs `body` with the remembered vault open, renewing its bookmark when iOS says it aged.
    public func withVault<T>(_ body: (HabitVault) throws -> T) throws -> T {
        try withVaultRoot { try body(HabitVault(root: $0)) }
    }

    /// The task side of the remembered vault, its parsed frontmatter kept here, out of the vault.
    public func withTaskVault<T>(_ body: (TaskVault) throws -> T) throws -> T {
        try withVaultRoot { try body(TaskVault(root: $0, cacheFolder: url)) }
    }

    private func withVaultRoot<T>(_ body: (URL) throws -> T) throws -> T {
        guard FileManager.default.fileExists(atPath: bookmarkURL.path) else { throw HelpyError.vaultNotChosen }
        var isStale = false
        let folder = try URL(resolvingBookmarkData: Data(contentsOf: bookmarkURL), bookmarkDataIsStale: &isStale)
        return try Self.withAccess(to: folder) { root in
            if isStale { try root.bookmarkData().write(to: bookmarkURL, options: .atomic) }
            return try body(root)
        }
    }

    /// Runs a habit tap's work. A failure is kept for the widget's red banner, a success clears it.
    public func recordTap(of name: String, _ work: () throws -> Void) throws {
        try record(name, into: tapFailureURL, work)
    }

    /// The same for a task tile, kept apart so a habit tap never clears a task failure.
    public func recordTaskTap(of name: String, _ work: () throws -> Void) throws {
        try record(name, into: taskTapFailureURL, work)
    }

    public func lastTapFailure() throws -> String? {
        try text(at: tapFailureURL)
    }

    public func lastTaskTapFailure() throws -> String? {
        try text(at: taskTapFailureURL)
    }

    /// Where in `day.next` the small tile's suggestion stands: back at the first once Helpy
    /// publishes another day or another list.
    public func suggestionIndex(for day: HelpyDay) throws -> Int {
        guard let data = try text(at: suggestionURL).map({ Data($0.utf8) }) else { return 0 }
        let shown = try JSONDecoder().decode(Suggestion.self, from: data)
        return shown == Suggestion(day, index: shown.index) ? shown.index : 0
    }

    /// « Autre tâche »: the next one in `day.next`, the first again after the last.
    public func showNextSuggestion(in day: HelpyDay) throws {
        guard !day.next.isEmpty else { return }
        let next = Suggestion(day, index: (try suggestionIndex(for: day) + 1) % day.next.count)
        try JSONEncoder().encode(next).write(to: suggestionURL, options: .atomic)
    }

    /// The task her tap just finished, for the agenda tile to cross out.
    public func rememberFinished(_ task: FinishedTask) throws {
        try JSONEncoder().encode(task).write(to: finishedTaskURL, options: .atomic)
    }

    /// The task a tap finished less than `freshFor` before `now`, handed out once. An older one
    /// is dropped: its crossing out belongs to a redraw long gone.
    public func takeFinishedTask(at now: Date, freshFor: TimeInterval) throws -> FinishedTask? {
        guard let text = try text(at: finishedTaskURL) else { return nil }
        try FileManager.default.removeItem(at: finishedTaskURL)
        let task = try JSONDecoder().decode(FinishedTask.self, from: Data(text.utf8))
        return now.timeIntervalSince(task.at) < freshFor ? task : nil
    }

    private func record(_ name: String, into failureURL: URL, _ work: () throws -> Void) throws {
        do {
            try work()
            if FileManager.default.fileExists(atPath: failureURL.path) { try FileManager.default.removeItem(at: failureURL) }
        } catch {
            try "« \(name) » : \(HelpyError.describe(error))".write(to: failureURL, atomically: true, encoding: .utf8)
        }
    }

    private func text(at fileURL: URL) throws -> String? {
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return nil }
        return try String(contentsOf: fileURL, encoding: .utf8)
    }

    static func withAccess<T>(to folder: URL, _ body: (URL) throws -> T) throws -> T {
        guard folder.startAccessingSecurityScopedResource() else { throw HelpyError.vaultAccessDenied(folder.path) }
        defer { folder.stopAccessingSecurityScopedResource() }
        return try body(folder)
    }
}

/// The suggestion shown, with the day and list it was counted in.
struct Suggestion: Codable, Equatable {
    let today: String
    let paths: [String]
    let index: Int

    init(_ day: HelpyDay, index: Int) {
        today = day.today
        paths = day.next.map(\.task.path)
        self.index = index
    }
}
