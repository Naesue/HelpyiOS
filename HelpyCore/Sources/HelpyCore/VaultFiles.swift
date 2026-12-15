import Foundation

/// Vault files read and written through NSFileCoordinator, so Obsidian and the Files
/// app see each edit as one change, never a half-written note.
///
/// Paths come back in Unicode NFC, as Obsidian names them, whatever form the disk
/// stored (« Tâches » can arrive decomposed).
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

    /// Reads the file when present, returning `nil` only if it vanished (`ENOENT`); every other
    /// error (permissions, unreadable UTF-8, coordination failure) still throws.
    func readIfPresent(_ relativePath: String) throws -> String? {
        do {
            return try read(relativePath)
        } catch where Self.isNoSuchFile(error) {
            return nil
        }
    }

    /// Reads, transforms and writes back under one write claim, so no other writer slips in between.
    func update(_ relativePath: String, _ transform: (String) throws -> String) throws {
        try coordinate(url(relativePath), writing: true) { fileURL in
            let edited = try transform(String(contentsOf: fileURL, encoding: .utf8))
            try edited.write(to: fileURL, atomically: true, encoding: .utf8)
        }
    }

    /// Creates the file or replaces its text, as Obsidian's `adapter.write`. Its folder must exist.
    func write(_ relativePath: String, _ text: String) throws {
        try coordinate(url(relativePath), writing: true) { try text.write(to: $0, atomically: true, encoding: .utf8) }
    }

    /// Fails when the folder exists or its parent does not.
    func makeFolder(_ relativePath: String) throws {
        try coordinate(url(relativePath), writing: true) {
            try FileManager.default.createDirectory(at: $0, withIntermediateDirectories: false)
        }
    }

    /// Nil when nothing is at the path.
    func stat(_ relativePath: String) throws -> FileStat? {
        try coordinate(url(relativePath), writing: false) { itemURL in
            do {
                return try FileStat(FileManager.default.attributesOfItem(atPath: itemURL.path), of: relativePath)
            } catch where Self.isNoSuchFile(error) {
                return nil
            }
        }
    }

    /// A folder's direct children as vault paths, dot files included, as Obsidian's `adapter.list`.
    func list(_ relativePath: String) throws -> FolderListing {
        try coordinate(url(relativePath), writing: false) { folderURL in
            let children = try FileManager.default.contentsOfDirectory(at: folderURL, includingPropertiesForKeys: [.isDirectoryKey])
            let paths: [(path: String, isFolder: Bool)] = try children.compactMap { childURL in
                do {
                    return (path: vaultPath(relativePath, childURL.lastPathComponent), isFolder: try childURL.isFolder)
                } catch where Self.isNoSuchFile(error) {
                    return nil
                }
            }
            return FolderListing(files: paths.filter { !$0.isFolder }.map { $0.path }, folders: paths.filter { $0.isFolder }.map { $0.path })
        }
    }

    /// Every note Obsidian's vault lists, in one walk: `.md` files outside dot folders, by path.
    func markdownFiles() throws -> [String: FileStat] {
        try coordinate(root, writing: false) { rootURL in
            guard let walk = FileManager.default.enumerator(atPath: rootURL.path) else { throw CocoaError(.fileReadNoSuchFile) }
            var notes: [String: FileStat] = [:]
            while let path = walk.nextObject() as? String {
                guard !(path as NSString).lastPathComponent.hasPrefix(".") else { walk.skipDescendants(); continue }
                guard path.hasSuffix(".md"), let attributes = walk.fileAttributes else { continue }
                let stat = try FileStat(attributes, of: path)
                if !stat.folder { notes[path.precomposedStringWithCanonicalMapping] = stat }
            }
            return notes
        }
    }

    private func vaultPath(_ folder: String, _ name: String) -> String {
        (folder.isEmpty ? name : "\(folder)/\(name)").precomposedStringWithCanonicalMapping
    }

    private static func isNoSuchFile(_ error: Error) -> Bool {
        if let cocoa = error as? CocoaError, cocoa.code == .fileReadNoSuchFile || cocoa.code == .fileNoSuchFile {
            return true
        }
        if let posix = error as? POSIXError, posix.code == .ENOENT {
            return true
        }
        return false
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

/// What Obsidian's `stat` carries of a vault item, and whether it is a folder.
struct FileStat: Encodable, Equatable {
    let folder: Bool
    /// Whole milliseconds since 1970, as Obsidian's `stat.mtime`.
    let mtime: Int
    let size: Int

    init(_ attributes: [FileAttributeKey: Any], of path: String) throws {
        guard let modified = attributes[.modificationDate] as? Date, let size = attributes[.size] as? NSNumber else {
            throw CocoaError(.fileReadUnknown, userInfo: [NSFilePathErrorKey: path])
        }
        folder = attributes[.type] as? FileAttributeType == .typeDirectory
        mtime = Int((modified.timeIntervalSince1970 * 1000).rounded(.down))
        self.size = size.intValue
    }
}

/// A folder's children, as Obsidian's `adapter.list` returns them.
struct FolderListing: Encodable, Equatable {
    let files: [String]
    let folders: [String]
}

private extension URL {
    var isFolder: Bool {
        get throws { try resourceValues(forKeys: [.isDirectoryKey]).isDirectory == true }
    }
}
