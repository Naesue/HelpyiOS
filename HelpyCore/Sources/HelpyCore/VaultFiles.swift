import Foundation

/// Vault files read and written through NSFileCoordinator, so Obsidian and the Files
/// app see each edit as one change, never a half-written note.
struct VaultFiles {
    let root: URL

    func url(_ relativePath: String) -> URL {
        root.appendingPathComponent(relativePath)
    }

    func exists(_ relativePath: String) -> Bool {
        FileManager.default.fileExists(atPath: url(relativePath).path)
    }

    func read(_ relativePath: String) throws -> String {
        try coordinate(url(relativePath), writing: false) { try String(contentsOf: $0, encoding: .utf8) }
    }

    /// Reads, transforms and writes back under one write claim, so no other writer slips in between.
    func update(_ relativePath: String, _ transform: (String) throws -> String) throws {
        try coordinate(url(relativePath), writing: true) { fileURL in
            let edited = try transform(String(contentsOf: fileURL, encoding: .utf8))
            try edited.write(to: fileURL, atomically: true, encoding: .utf8)
        }
    }

    private func coordinate<T>(_ fileURL: URL, writing: Bool, _ body: (URL) throws -> T) throws -> T {
        var coordinationError: NSError?
        var outcome: Result<T, Error>?
        let coordinator = NSFileCoordinator()
        let access = { (coordinatedURL: URL) in outcome = Result { try body(coordinatedURL) } }
        if writing {
            coordinator.coordinate(writingItemAt: fileURL, options: .forMerging, error: &coordinationError, byAccessor: access)
        } else {
            coordinator.coordinate(readingItemAt: fileURL, options: [], error: &coordinationError, byAccessor: access)
        }
        if let coordinationError { throw coordinationError }
        return try outcome!.get()
    }
}
