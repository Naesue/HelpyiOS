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

    /// ▶ or ■ on a tile: a chrono the published day shows running stops, any other starts. The
    /// day read is the one the tap before republished (`SharedContainer.withTaskTap` runs taps one
    /// at a time), so a second tap before the tile redraws undoes the first, as its glyph says.
    public func toggleChrono(_ path: String) throws {
        let isRunning = try day().running.contains(path)
        HelpyLog.taps.log("chrono of \(path, privacy: .public): \(isRunning ? "stop" : "start", privacy: .public)")
        try isRunning ? stop(path) : start(path)
    }

    public func complete(_ path: String) throws {
        try tap(.complete, path)
    }

    private func tap(_ verb: TaskBridge.Verb, _ path: String) throws {
        try TaskBridge(files: files, cache: cache).run(verb, on: path)
    }
}
