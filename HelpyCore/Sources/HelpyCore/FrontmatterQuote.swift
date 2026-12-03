import Foundation

/// How a one-line value is quoted: read from the value a key or an item holds, and written back.
extension Frontmatter {
    /// How a one-line value is written; nil for a shape this editor leaves alone. A quoted value
    /// is one text only when its quote closes at its end: `"a": "b"` is a map with a quoted key.
    enum Quote {
        case plain, single, double

        init?(value: String) {
            switch value.first {
            case .some("\""):
                guard Self.closesAtEnd(value, Self.doubleQuoteEnd(value)) else { return nil }
                self = .double
            case .some("'"):
                guard Self.closesAtEnd(value, Self.singleQuoteEnd(value)) else { return nil }
                self = .single
            case let first? where "|>[{&*!%@`".contains(first): return nil
            default: self = .plain
            }
        }

        private static func closesAtEnd(_ value: String, _ end: String.Index?) -> Bool {
            end.map { value.index(after: $0) == value.endIndex } ?? false
        }

        /// Where the double quote that opens `value` closes, past each `\` escape.
        private static func doubleQuoteEnd(_ value: String) -> String.Index? {
            var index = value.index(after: value.startIndex)
            while index < value.endIndex {
                switch value[index] {
                case "\\": index = value.index(index, offsetBy: 2, limitedBy: value.endIndex) ?? value.endIndex
                case "\"": return index
                default: index = value.index(after: index)
                }
            }
            return nil
        }

        /// Where the single quote that opens `value` closes, past each `''` escape.
        private static func singleQuoteEnd(_ value: String) -> String.Index? {
            var index = value.index(after: value.startIndex)
            while let quote = value[index...].firstIndex(of: "'") {
                let after = value.index(after: quote)
                guard after < value.endIndex, value[after] == "'" else { return quote }
                index = value.index(after: after)
            }
            return nil
        }
    }

    /// What YAML's core schema reads as a number, a boolean or null, and the YAML 1.1 forms
    /// (`yes`, `12:30`) an older reader still takes for one.
    private static let nonText = #"^(?:[-+]?(?:[0-9][0-9_]*(?:\.[0-9_]*)?|\.[0-9][0-9_]*)(?:[eE][-+]?[0-9]+)?|0x[0-9a-fA-F_]+|0o?[0-7_]+|0b[01_]+|[-+]?\.(?:inf|Inf|INF)|\.(?:nan|NaN|NAN)|[0-9]+(?::[0-5]?[0-9])+(?:\.[0-9_]*)?|(?i:true|false|null|yes|no|on|off|y|n)|~)$"#

    /// Keeps the quotes the value had; a plain or new value is quoted only when YAML would read it otherwise.
    static func quoted(_ text: String, like quote: Quote) -> String {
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
