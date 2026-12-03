import Foundation

/// The task side of a Helpy vault: her day, as Helpy last published it in
/// `_app/tasks-index.json` or republishes it after midnight, and the taps that change it
/// (`TaskActions`).
public struct TaskVault {
    let files: VaultFiles
    /// The frontmatter a tap's boot of Helpy's code parsed, kept for the next tap.
    let cache: FrontmatterCache

    /// `cacheFolder` is the app group's, never the vault's: Sync would carry it to every device.
    public init(root: URL, cacheFolder: URL) {
        files = VaultFiles(root: root)
        cache = FrontmatterCache(folder: cacheFolder)
    }

    public func day() throws -> HelpyDay {
        try HelpyDay(Sidecar.read(from: files).decode(Sidecar.DayPayload.self))
    }

    /// Her day on the device's date at `now`. A day Helpy built for another date, as at every
    /// midnight, is republished first by Helpy's own refresh: one boot, as a tap.
    public func day(on now: Date) throws -> HelpyDay {
        let today = DayKey.of(now)
        let published = try day()
        guard published.today != today else { return published }
        try TaskBridge(files: files, cache: cache).refresh()
        return try republishedDay(for: today)
    }

    private func republishedDay(for today: String) throws -> HelpyDay {
        let republished = try day()
        guard republished.today == today else { throw HelpyError.dayNotToday(published: republished.today, device: today) }
        return republished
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
