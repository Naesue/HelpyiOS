import Foundation

/// A note's text with line-based edits to its top-level frontmatter keys: the iPhone's side of
/// Obsidian's `processFrontMatter`. A changed key's lines are replaced, added before the closing
/// `---` or removed, and every other byte stays. Only a one-line value and a list of one-line
/// values are edited, and a list is written as Obsidian writes one in her notes: `key:`, then a
/// `  - item` line each, or `key: []` when it is empty. A key holding a map, a nested list or a
/// text over several lines fails loud rather than rewriting YAML.
///
/// This file writes an edit; `FrontmatterBlock` finds the block and a key's lines in it,
/// `FrontmatterItem` reads a list's items, `FrontmatterQuote` reads and writes quotes.
struct Frontmatter {
    enum Value: Equatable {
        case text(String)
        /// A number or a boolean, written as is.
        case literal(String)
        case null
        case list([String])
    }

    enum Edit: Equatable {
        case set(String, Value)
        case remove(String)
    }

    private(set) var text: String
    let path: String

    mutating func apply(_ edits: [Edit]) throws {
        var lines = text.components(separatedBy: "\n")
        for edit in edits { try apply(edit, to: &lines) }
        text = lines.joined(separator: "\n")
    }

    private func apply(_ edit: Edit, to lines: inout [String]) throws {
        let body = try bodyRange(of: lines)
        switch edit {
        case .set(let key, let value):
            guard let index = Self.lineIndex(of: key, in: lines, body: body) else {
                return lines.insert(contentsOf: Self.rendered(key, value, like: Written()), at: body.upperBound)
            }
            let (span, written) = try heldValue(of: key, at: index, in: lines, body: body)
            lines.replaceSubrange(span, with: Self.rendered(key, value, like: written))
        case .remove(let key):
            guard let index = Self.lineIndex(of: key, in: lines, body: body) else { return }
            lines.removeSubrange(try heldValue(of: key, at: index, in: lines, body: body).span)
        }
    }

    private static func rendered(_ key: String, _ value: Value, like written: Written) -> [String] {
        switch value {
        case .null: return ["\(key):"]
        case .literal(let literal): return ["\(key): \(literal)"]
        case .text(let text): return ["\(key): \(quoted(text, like: written.quote))"]
        case .list(let items) where items.isEmpty: return ["\(key): []"]
        case .list(let items):
            return ["\(key):"] + items.enumerated().map { "\(written.itemIndent)- \(quoted($0.element, like: written.itemQuote(at: $0.offset)))" }
        }
    }
}
