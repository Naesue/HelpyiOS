import Foundation

/// Where the frontmatter block sits in a note's lines, and which of its lines a key's value holds.
extension Frontmatter {
    func bodyRange(of lines: [String]) throws -> Range<Int> {
        guard lines.first == "---", let closing = lines.dropFirst().firstIndex(of: "---") else {
            throw HelpyError.missingFrontmatter(path)
        }
        return 1..<closing
    }

    static func lineIndex(of key: String, in lines: [String], body: Range<Int>) -> Int? {
        body.first { lines[$0].hasPrefix(key + ":") && [nil, " ", "\t"].contains(lines[$0].dropFirst(key.count + 1).first) }
    }

    /// The lines `key`'s value spans from its own line at `index`, and how it is written.
    func heldValue(of key: String, at index: Int, in lines: [String], body: Range<Int>) throws -> (span: Range<Int>, written: Written) {
        let value = lines[index].dropFirst(key.count + 1).trimmingCharacters(in: .whitespaces)
        let items = value.isEmpty ? Self.items(after: index, in: lines, body: body) : []
        let span = index..<(index + 1 + items.count)
        guard !Self.continues(after: span.upperBound - 1, in: lines, body: body), let written = Self.written(value, items) else {
            throw HelpyError.frontmatterShapeUnknown(path: path, key: key)
        }
        return (span, written)
    }

    /// A list item or an indented line after a value belongs to it.
    private static func continues(after index: Int, in lines: [String], body: Range<Int>) -> Bool {
        let rest = lines[(index + 1)..<body.upperBound]
        guard let next = rest.first(where: { !$0.trimmingCharacters(in: .whitespaces).isEmpty }) else { return false }
        return next.hasPrefix(" ") || next.hasPrefix("\t") || next == "-" || next.hasPrefix("- ")
    }
}
