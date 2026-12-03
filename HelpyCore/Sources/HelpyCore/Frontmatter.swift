import Foundation

/// A note's text with line-based edits to its top-level frontmatter keys: the iPhone's side of
/// Obsidian's `processFrontMatter`. A changed key's line is replaced, added before the closing
/// `---` or removed, and every other byte stays. Only one-line values are edited: a key holding
/// a list, a map or a text over several lines fails loud rather than rewriting YAML.
struct Frontmatter {
    enum Value: Equatable {
        case text(String)
        /// A number or a boolean, written as is.
        case literal(String)
        case null
    }

    enum Edit: Equatable {
        case set(String, Value)
        case remove(String)
    }

    /// How a key's one-line value is written; nil for a shape this editor leaves alone.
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
                return lines.insert(Self.line(key, value, quote: .plain), at: body.upperBound)
            }
            lines[index] = try Self.line(key, value, quote: quote(at: index, key: key, in: lines, body: body))
        case .remove(let key):
            guard let index = Self.lineIndex(of: key, in: lines, body: body) else { return }
            _ = try quote(at: index, key: key, in: lines, body: body)
            lines.remove(at: index)
        }
    }

    private func bodyRange(of lines: [String]) throws -> Range<Int> {
        guard lines.first == "---", let closing = lines.dropFirst().firstIndex(of: "---") else {
            throw HelpyError.missingFrontmatter(path)
        }
        return 1..<closing
    }

    private func quote(at index: Int, key: String, in lines: [String], body: Range<Int>) throws -> Quote {
        let value = lines[index].dropFirst(key.count + 1).trimmingCharacters(in: .whitespaces)
        guard !Self.continues(after: index, in: lines, body: body), let quote = Quote(value: value) else {
            throw HelpyError.frontmatterShapeUnknown(path: path, key: key)
        }
        return quote
    }

    private static func lineIndex(of key: String, in lines: [String], body: Range<Int>) -> Int? {
        body.first { lines[$0].hasPrefix(key + ":") && [nil, " ", "\t"].contains(lines[$0].dropFirst(key.count + 1).first) }
    }

    /// A list item or an indented line after a key belongs to it.
    private static func continues(after index: Int, in lines: [String], body: Range<Int>) -> Bool {
        let rest = lines[(index + 1)..<body.upperBound]
        guard let next = rest.first(where: { !$0.trimmingCharacters(in: .whitespaces).isEmpty }) else { return false }
        return next.hasPrefix(" ") || next.hasPrefix("\t") || next == "-" || next.hasPrefix("- ")
    }

    private static func line(_ key: String, _ value: Value, quote: Quote) -> String {
        switch value {
        case .null: return "\(key):"
        case .literal(let literal): return "\(key): \(literal)"
        case .text(let text): return "\(key): \(quoted(text, like: quote))"
        }
    }

    /// Keeps the quotes the line had; a plain or new value is quoted only when YAML would read it otherwise.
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
