import Foundation

/// A key's list items, and how its value is written now.
extension Frontmatter {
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

    /// `[]` is an empty list and `- ` lines a list; nil when an item is not a one-line value.
    static func written(_ value: String, _ items: [Item]) -> Written? {
        if value == "[]" { return Written() }
        guard let first = items.first else { return Quote(value: value).map { Written(quote: $0) } }
        let quotes = items.compactMap(\.quote)
        return quotes.count == items.count ? Written(itemIndent: first.indent, itemQuotes: quotes) : nil
    }

    /// The `- ` lines right after `index`, at the first one's indent.
    static func items(after index: Int, in lines: [String], body: Range<Int>) -> [Item] {
        var items: [Item] = []
        for line in lines[(index + 1)..<body.upperBound] {
            guard let item = Item(line), item.indent == (items.first?.indent ?? item.indent) else { break }
            items.append(item)
        }
        return items
    }
}
