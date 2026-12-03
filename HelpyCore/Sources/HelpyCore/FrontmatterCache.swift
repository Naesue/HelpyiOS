import Foundation

/// The frontmatter `ObsidianApp` parsed, kept between boots in the app group so a tap parses
/// only the notes whose mtime or size changed since: three thousand notes are too many to
/// parse on every tap. Its JSON is the shim's (`{path: {mtime, size, frontmatter}}`); this
/// side only keeps it. Entries check themselves against each note's stat, so the app and the
/// widget can both write it, last one wins.
struct FrontmatterCache {
    let url: URL

    init(folder: URL) {
        url = folder.appendingPathComponent("frontmatter-cache.json")
    }

    /// `{}` until a first boot kept something.
    func load() throws -> String {
        guard FileManager.default.fileExists(atPath: url.path) else { return "{}" }
        return try String(contentsOf: url, encoding: .utf8)
    }

    func save(_ json: String) throws {
        try json.write(to: url, atomically: true, encoding: .utf8)
    }
}
