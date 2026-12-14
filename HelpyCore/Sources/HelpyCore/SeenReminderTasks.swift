import Foundation

/// The task uuids this iPhone has seen in the vault, kept in the app group so Helpy's diff
/// removes a missing task's reminder only when this phone once held it (never a task made on
/// the PC that Sync has not brought yet). Helpy computes the merged list (`diff.seenUuids`);
/// this side only stores it.
struct SeenReminderTasks {
    let url: URL

    init(folder: URL) {
        url = folder.appendingPathComponent("reminder-seen-tasks.json")
    }

    /// Empty until a first sync kept the vault's task uuids.
    func load() throws -> [String] {
        guard FileManager.default.fileExists(atPath: url.path) else { return [] }
        return try JSONDecoder().decode([String].self, from: Data(contentsOf: url))
    }

    func save(_ uuids: [String]) throws {
        try JSONEncoder().encode(uuids).write(to: url, options: .atomic)
    }
}
