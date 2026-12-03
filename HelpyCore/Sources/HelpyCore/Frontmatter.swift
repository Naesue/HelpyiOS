import Foundation

/// A note's text with line-based edits to its top-level frontmatter keys: the iPhone's side of
/// Obsidian's `processFrontMatter`. A changed key's lines are replaced, added before the closing
/// `---` or removed, and every other byte stays. Only a one-line value and a list of one-line
/// values are edited, and a list is written as Obsidian writes one in her notes: `key:`, then a
/// `  - item` line each, or `key: []` when it is empty. A key holding a map, a nested list or a
/// text over several lines fails loud rather than rewriting YAML.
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

    /// How a one-line value is written; nil for a shape this editor leaves alone.
    enum Quote {
        case plain, single, double

        init?(value: String) {
            switch value.first {
            case .some("\"") where Self.closes(value, with: "\"") && value.dropLast().reversed().prefix(while: { $0 == "\\" }).count % 2 == 0:
                self = .double
            case .some("'") where Self.closes(value, with: "'"): self = .single
            case let first? where "\"'|>[{&*!%@`".contains(first): return nil
            default: self = .plain
            }
        }

        private static func closes(_ value: String, with mark: Character) -> Bool {
            value.count > 1 && value.last == mark
        }
    }

    /// How a key's value is written now, so its rewrite keeps the quotes and the items' indent it
    /// had. A new key or a new item is written as Obsidian writes it.
    struct Written {
        var quote = Quote.plain
        var itemIndent = "  "
        var itemQuotes: [Quote] = []

        func itemQuote(at index: Int) -> Quote {
            itemQuotes.indices.contains(index) ? itemQuotes[index] : .plain
        }
    }

    /// A list line, `<indent>- <value>`.
    struct Item {
        let indent: String
        let value: String

        init?(_ line: String) {
            let indent = String(line.prefix(while: { $0 == " " }))
            let rest = line.dropFirst(indent.count)
            guard rest == "-" || rest.hasPrefix("- ") else { return nil }
            self.indent = indent
            value = rest.dropFirst().trimmingCharacters(in: .whitespaces)
        }

        /// Nil when the item opens a map or another list, or does not close on its line.
        var quote: Quote? {
            guard let quote = Quote(value: value) else { return nil }
            let opensCollection = value == "-" || value.hasPrefix("- ") || value.hasPrefix("? ") || value.contains(": ") || value.hasSuffix(":")
            return quote == .plain && opensCollection ? nil : quote
        }
    }

    /// What YAML's core schema reads as a number, a boolean or null, and the YAML 1.1 forms
    /// (`yes`, `12:30`) an older reader still takes for one.
    private static let nonText = #"^(?:[-+]?(?:[0-9][0-9_]*(?:\.[0-9_]*)?|\.[0-9][0-9_]*)(?:[eE][-+]?[0-9]+)?|0x[0-9a-fA-F_]+|0o?[0-7_]+|0b[01_]+|[-+]?\.(?:inf|Inf|INF)|\.(?:nan|NaN|NAN)|[0-9]+(?::[0-5]?[0-9])+(?:\.[0-9_]*)?|(?i:true|false|null|yes|no|on|off|y|n)|~)$"#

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

    private func bodyRange(of lines: [String]) throws -> Range<Int> {
        guard lines.first == "---", let closing = lines.dropFirst().firstIndex(of: "---") else {
            throw HelpyError.missingFrontmatter(path)
        }
        return 1..<closing
    }

    /// The lines `key`'s value spans from its own line at `index`, and how it is written.
    private func heldValue(of key: String, at index: Int, in lines: [String], body: Range<Int>) throws -> (span: Range<Int>, written: Written) {
        let value = lines[index].dropFirst(key.count + 1).trimmingCharacters(in: .whitespaces)
        let items = value.isEmpty ? Self.items(after: index, in: lines, body: body) : []
        let span = index..<(index + 1 + items.count)
        guard !Self.continues(after: span.upperBound - 1, in: lines, body: body), let written = Self.written(value, items) else {
            throw HelpyError.frontmatterShapeUnknown(path: path, key: key)
        }
        return (span, written)
    }

    /// `[]` is an empty list and `- ` lines a list; nil when an item is not a one-line value.
    private static func written(_ value: String, _ items: [Item]) -> Written? {
        if value == "[]" { return Written() }
        guard let first = items.first else { return Quote(value: value).map { Written(quote: $0) } }
        let quotes = items.compactMap(\.quote)
        return quotes.count == items.count ? Written(itemIndent: first.indent, itemQuotes: quotes) : nil
    }

    /// The `- ` lines right after `index`, at the first one's indent.
    private static func items(after index: Int, in lines: [String], body: Range<Int>) -> [Item] {
        var items: [Item] = []
        for line in lines[(index + 1)..<body.upperBound] {
            guard let item = Item(line), item.indent == (items.first?.indent ?? item.indent) else { break }
            items.append(item)
        }
        return items
    }

    private static func lineIndex(of key: String, in lines: [String], body: Range<Int>) -> Int? {
        body.first { lines[$0].hasPrefix(key + ":") && [nil, " ", "\t"].contains(lines[$0].dropFirst(key.count + 1).first) }
    }

    /// A list item or an indented line after a value belongs to it.
    private static func continues(after index: Int, in lines: [String], body: Range<Int>) -> Bool {
        let rest = lines[(index + 1)..<body.upperBound]
        guard let next = rest.first(where: { !$0.trimmingCharacters(in: .whitespaces).isEmpty }) else { return false }
        return next.hasPrefix(" ") || next.hasPrefix("\t") || next == "-" || next.hasPrefix("- ")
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

    /// Keeps the quotes the value had; a plain or new value is quoted only when YAML would read it otherwise.
    private static func quoted(_ text: String, like quote: Quote) -> String {
        if quote == .single, !hasControl(text) { return "'" + text.replacingOccurrences(of: "'", with: "''") + "'" }
        if quote == .plain, isPlain(text) { return text }
        return doubleQuoted(text)
    }

    private static func isPlain(_ text: String) -> Bool {
        guard let first = text.first, let last = text.last, !first.isWhitespace, !last.isWhitespace,
              !"-?:,[]{}#&*!|>'\"%@`".contains(first), last != ":", !text.contains(": "), !text.contains(" #"),
              !hasControl(text) else { return false }
        return text.range(of: nonText, options: .regularExpression) == nil
    }

    private static func hasControl(_ text: String) -> Bool {
        text.unicodeScalars.contains(where: isControl)
    }

    /// C0 and C1 controls only: an emoji's zero-width joiner stays as it is.
    private static func isControl(_ scalar: Unicode.Scalar) -> Bool {
        scalar.properties.generalCategory == .control
    }

    private static func doubleQuoted(_ text: String) -> String {
        let escaped = text.unicodeScalars.map { scalar -> String in
            switch scalar {
            case "\"": return "\\\""
            case "\\": return "\\\\"
            case "\n": return "\\n"
            case "\t": return "\\t"
            case "\r": return "\\r"
            case _ where isControl(scalar): return String(format: "\\u%04X", scalar.value)
            default: return String(scalar)
            }
        }
        return "\"" + escaped.joined() + "\""
    }
}
