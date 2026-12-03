import Foundation
import os

/// The app-group folder the app and its widget share: it holds the vault bookmark, the last
/// habit and task tap failures, and Helpy's parsed frontmatter (`FrontmatterCache`).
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
    var taskTapLockURL: URL { url.appendingPathComponent("task-tap.lock") }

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

    /// One task tap of the app or the widgets: Helpy's action runs once every tap before it has
    /// finished, so it acts on the vault as they left it. A second ■ while Helpy still stops the
    /// first one's chrono would otherwise find it open, or already closed, half-way.
    public func withTaskTap<T>(_ body: (TaskVault) throws -> T) throws -> T {
        try holdingTaskTapLock { try withTaskVault(body) }
    }

    /// An exclusive `flock` on a file of the group, so it holds across both processes; closing
    /// the file releases it.
    func holdingTaskTapLock<T>(_ body: () throws -> T) throws -> T {
        let descriptor = open(taskTapLockURL.path, O_CREAT | O_RDWR, 0o600)
        guard descriptor >= 0 else { throw HelpyError.tapQueueUnavailable(String(cString: strerror(errno))) }
        defer { close(descriptor) }
        guard flock(descriptor, LOCK_EX) == 0 else { throw HelpyError.tapQueueUnavailable(String(cString: strerror(errno))) }
        return try body()
    }

    /// Every vault access of the app and the widgets, so each failure of Helpy's code names its build.
    private func withVaultRoot<T>(_ body: (URL) throws -> T) throws -> T {
        guard FileManager.default.fileExists(atPath: bookmarkURL.path) else { throw HelpyError.vaultNotChosen }
        var isStale = false
        let folder = try URL(resolvingBookmarkData: Data(contentsOf: bookmarkURL), bookmarkDataIsStale: &isStale)
        return try Self.withAccess(to: folder) { root in
            if isStale { try root.bookmarkData().write(to: bookmarkURL, options: .atomic) }
            return try HelpyBuild.dating(failuresIn: VaultFiles(root: root)) { try body(root) }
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

    private func record(_ name: String, into failureURL: URL, _ work: () throws -> Void) throws {
        do {
            try work()
            if FileManager.default.fileExists(atPath: failureURL.path) { try FileManager.default.removeItem(at: failureURL) }
        } catch {
            let failure = "« \(name) » : \(HelpyError.describe(error))"
            HelpyLog.taps.error("\(failure, privacy: .public)")
            try failure.write(to: failureURL, atomically: true, encoding: .utf8)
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
