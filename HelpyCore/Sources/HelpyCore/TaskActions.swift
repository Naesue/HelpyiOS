import Foundation

/// Her taps on a task tile. Each runs Helpy's own flow (`TaskBridge`), then Helpy's own refresh
/// rewrites the index; the tiles then read the day Helpy published (`day()`), never a guess at
/// what the tap changed.
extension TaskVault {
    /// Its chrono starts, or its paused one resumes.
    public func start(_ path: String) throws {
        try tap(.start, path)
    }

    /// Its open chrono stops, or its paused one.
    public func stop(_ path: String) throws {
        try tap(.stop, path)
    }

    public func complete(_ path: String) throws {
        try tap(.complete, path)
    }

    private func tap(_ verb: TaskBridge.Verb, _ path: String) throws {
        try TaskBridge(files: files, cache: cache).run(verb, on: path)
    }
}
