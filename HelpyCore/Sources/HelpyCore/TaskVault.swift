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

    /// One index rewrite at a time in this process: a tile's refresh that read the notes before a
    /// tap never publishes over the tap's day, and two tiles reloading at midnight refresh once.
    static let indexRewrite = NSLock()

    /// Her day on the date of `now`. Past midnight Obsidian is asleep on the iPhone and the index
    /// is still yesterday's, so Helpy's own refresh publishes the new day first.
    public func day(on now: Date) throws -> HelpyDay {
        try Self.indexRewrite.withLock {
            let published = try day()
            if published.today == DayKey.of(now) { return published }
            try TaskBridge(files: files, cache: cache).refresh()
            let refreshed = try day()
            guard refreshed.today == DayKey.of(now) else { throw HelpyError.dayNotToday }
            return refreshed
        }
    }
}

/// The device's date as Helpy writes `today`.
enum DayKey {
    static func of(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: date)
    }
}
