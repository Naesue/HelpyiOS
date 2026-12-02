import Foundation

/// The app-group folder the app and its widget share: it holds the vault bookmark
/// and the last tap failure.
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
        guard FileManager.default.fileExists(atPath: bookmarkURL.path) else { throw HelpyError.vaultNotChosen }
        var isStale = false
        let folder = try URL(resolvingBookmarkData: Data(contentsOf: bookmarkURL), bookmarkDataIsStale: &isStale)
        return try Self.withAccess(to: folder) { root in
            if isStale { try root.bookmarkData().write(to: bookmarkURL, options: .atomic) }
            return try body(HabitVault(root: root))
        }
    }

    /// Runs a tap's work. A failure is kept for the widget's red banner, a success clears it.
    public func recordTap(of name: String, _ work: () throws -> Void) throws {
        do {
            try work()
            if FileManager.default.fileExists(atPath: tapFailureURL.path) { try FileManager.default.removeItem(at: tapFailureURL) }
        } catch {
            try "« \(name) » : \(HelpyError.describe(error))".write(to: tapFailureURL, atomically: true, encoding: .utf8)
        }
    }

    public func lastTapFailure() throws -> String? {
        guard FileManager.default.fileExists(atPath: tapFailureURL.path) else { return nil }
        return try String(contentsOf: tapFailureURL, encoding: .utf8)
    }

    static func withAccess<T>(to folder: URL, _ body: (URL) throws -> T) throws -> T {
        guard folder.startAccessingSecurityScopedResource() else { throw HelpyError.vaultAccessDenied(folder.path) }
        defer { folder.stopAccessingSecurityScopedResource() }
        return try body(folder)
    }
}
