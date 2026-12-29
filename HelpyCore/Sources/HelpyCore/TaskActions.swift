import Foundation

/// Her taps on a task tile. Each runs Helpy's own flow (`TaskBridge`), then Helpy's own refresh
/// rewrites the index, and the day comes back as Helpy published it, never as a guess at what
/// the tap changed.
extension TaskVault {
    /// Its chrono starts, or its paused one resumes.
    public func start(_ path: String) throws -> HelpyDay {
        try tap(.start, path)
    }

    /// Its open chrono stops, or its paused one.
    public func stop(_ path: String) throws -> HelpyDay {
        try tap(.stop, path)
    }

    public func complete(_ path: String) throws -> HelpyDay {
        try tap(.complete, path)
    }

    /// Its done, kept with the index Helpy published before it, so a tile can cross the task out
    /// where she ticked it before Helpy's new day takes its place.
    public func finish(_ path: String) throws -> FinishedTask {
        let before = try files.read(HabitVault.sidecarPath)
        _ = try complete(path)
        return FinishedTask(path: path, at: Date(), index: before)
    }

    private func tap(_ verb: TaskBridge.Verb, _ path: String) throws -> HelpyDay {
        try Self.indexRewrite.withLock {
            try TaskBridge(files: files, cache: cache).run(verb, on: path)
            return try day()
        }
    }
}

/// A task her tap just finished, and Helpy's index from before, which still lists it.
public struct FinishedTask: Codable, Equatable {
    public let path: String
    public let at: Date
    let index: String

    /// Her day as the tile showed it when she ticked the task.
    public func dayBefore() throws -> HelpyDay {
        try HelpyDay(Sidecar.parse(index).payload)
    }
}
