import Foundation
import JavaScriptCore

/// What `ObsidianApp` stands on: the vault's files through `VaultFiles`, frontmatter writes
/// through `Frontmatter`, and the French wording of the refusals the shim raises. It reads
/// and writes what it is told to; what a value means stays in Helpy. A Swift error becomes
/// an exception in the JavaScript that called in (`HabitHost.surfacing`).
struct VaultHost {
    let files: VaultFiles
    /// `FrontmatterCache`'s JSON, which the shim reads once when it starts.
    let rememberedFrontmatter: String

    /// The `host` object `ObsidianApp.source` receives.
    func object(in context: JSContext) -> JSValue {
        let host = JSValue(newObjectIn: context)!
        host.setValue(rememberedFrontmatter, forProperty: "rememberedFrontmatter")
        host.setValue(read, forProperty: "read")
        host.setValue(readIfPresent, forProperty: "readIfPresent")
        host.setValue(write, forProperty: "write")
        host.setValue(stat, forProperty: "stat")
        host.setValue(list, forProperty: "list")
        host.setValue(mkdir, forProperty: "mkdir")
        host.setValue(markdownFiles, forProperty: "markdownFiles")
        host.setValue(setFrontmatter, forProperty: "setFrontmatter")
        host.setValue(memberMissing, forProperty: "memberMissing")
        host.setValue(linkAmbiguous, forProperty: "linkAmbiguous")
        host.setValue(frontmatterUnreadable, forProperty: "frontmatterUnreadable")
        return host
    }

    var read: @convention(block) (String) -> String? {
        { path in HabitHost.surfacing { try files.read(path) } }
    }

    var readIfPresent: @convention(block) (String) -> String? {
        { path in HabitHost.surfacing { try files.readIfPresent(path) } ?? nil }
    }

    var write: @convention(block) (String, String) -> Void {
        { path, text in _ = HabitHost.surfacing { try files.write(path, text) } }
    }

    /// `{folder, mtime, size}` as JSON, or nothing when the path is empty.
    var stat: @convention(block) (String) -> String? {
        { path in HabitHost.surfacing { try files.stat(path).map { try Self.json($0) } } ?? nil }
    }

    /// `{files, folders}` as JSON.
    var list: @convention(block) (String) -> String? {
        { path in HabitHost.surfacing { try Self.json(files.list(path)) } }
    }

    var mkdir: @convention(block) (String) -> Void {
        { path in _ = HabitHost.surfacing { try files.makeFolder(path) } }
    }

    /// `{path: {folder, mtime, size}}` for every note, as JSON.
    var markdownFiles: @convention(block) () -> String? {
        { HabitHost.surfacing { try Self.json(files.markdownFiles()) } }
    }

    /// Applies the shim's changed keys, `[{key, kind, text}]` as JSON, to the note's current text.
    var setFrontmatter: @convention(block) (String, String) -> Void {
        { path, changes in _ = HabitHost.surfacing { try applyFrontmatter(changes, to: path) } }
    }

    var memberMissing: @convention(block) (String) -> String {
        { name in HelpyError.obsidianMemberMissing(name).message }
    }

    var linkAmbiguous: @convention(block) (String, JSValue) -> String {
        { name, paths in HelpyError.linkAmbiguous(name: name, paths: paths.toArray()!.map { "\($0)" }).message }
    }

    var frontmatterUnreadable: @convention(block) (String, String) -> String {
        { path, detail in HelpyError.frontmatterUnreadable(path: path, detail: detail).message }
    }

    func applyFrontmatter(_ changes: String, to path: String) throws {
        let edits = try JSONDecoder().decode([FrontmatterChange].self, from: Data(changes.utf8)).map { try $0.edit(in: path) }
        try files.update(path) { text in
            var frontmatter = Frontmatter(text: text, path: path)
            try frontmatter.apply(edits)
            return frontmatter.text
        }
    }

    static func json<T: Encodable>(_ value: T) throws -> String {
        String(decoding: try JSONEncoder().encode(value), as: UTF8.self)
    }
}

/// One key the shim's `processFrontMatter` changed. `list` carries its one-line `items`; `other`
/// is a new value `Frontmatter` cannot write (a map, a list holding one).
struct FrontmatterChange: Decodable {
    enum Kind: String, Decodable {
        case text, literal, null, remove, list, other
    }

    /// One value of a `list`.
    struct Item: Decodable {
        let kind: Kind
        let text: String?
    }

    let key: String
    let kind: Kind
    let text: String?
    let items: [Item]?

    func edit(in path: String) throws -> Frontmatter.Edit {
        switch (kind, items) {
        case (.remove, _): return .remove(key)
        case (.list, let items?): return .setList(key, try items.map { try value($0.kind, $0.text, in: path) })
        default: return .set(key, try value(kind, text, in: path))
        }
    }

    private func value(_ kind: Kind, _ text: String?, in path: String) throws -> Frontmatter.Value {
        switch (kind, text) {
        case (.null, _): return .null
        case (.text, let text?): return .text(text)
        case (.literal, let literal?): return .literal(literal)
        default: throw HelpyError.frontmatterShapeUnknown(path: path, key: key)
        }
    }
}
