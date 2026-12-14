import Foundation

/// The task side of a Helpy vault: her day, as Helpy last published it in
/// `_app/.sidecar/tasks-index.json`, and the taps that change it (`TaskActions`).
public struct TaskVault {
    let files: VaultFiles
    /// The frontmatter a tap's boot of Helpy's code parsed, kept for the next tap.
    let cache: FrontmatterCache
    /// The task uuids this iPhone has seen in the vault, kept beside the frontmatter cache.
    let seenReminderTasks: SeenReminderTasks

    /// `cacheFolder` is the app group's, never the vault's: Sync would carry it to every device.
    public init(root: URL, cacheFolder: URL) {
        files = VaultFiles(root: root)
        cache = FrontmatterCache(folder: cacheFolder)
        seenReminderTasks = SeenReminderTasks(folder: cacheFolder)
    }

    public func day() throws -> HelpyDay {
        try HelpyDay(Sidecar.read(from: files).payload)
    }
}
