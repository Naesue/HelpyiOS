import Foundation

/// A daily note's text, with access to the `habits:` map in its frontmatter.
///
/// Edits stay line-based so every other property keeps its exact bytes. Only the block
/// style Obsidian writes is understood (`habits:` then `  name: 2`, or `habits: {}`);
/// anything else fails loud instead of guessing at YAML.
public struct DailyNote: Equatable {
    public private(set) var text: String
    let path: String

    public init(text: String, path: String) {
        self.text = text
        self.path = path
    }

    /// Mirrors Helpy's progress read: a numeric count, 0 when absent or not a number (Anki's object).
    public func count(of name: String) throws -> Int {
        guard case .number(let value)? = try habitsBlock().entries[name]?.value else { return 0 }
        return value
    }

    /// The count a +1 starts from. Refuses a non-numeric entry rather than overwrite it.
    public func countBeforeBump(of name: String) throws -> Int {
        switch try habitsBlock().entries[name]?.value {
        case nil: return 0
        case .number(let value)?: return value
        case .other?: throw HabitError.nonNumericHabit(name)
        }
    }

    public mutating func setCount(_ value: Int, of name: String) throws {
        var lines = text.components(separatedBy: "\n")
        try habitsBlock().write("\(name): \(value)", for: name, into: &lines)
        text = lines.joined(separator: "\n")
    }

    func habitsBlock() throws -> HabitsBlock {
        let lines = text.components(separatedBy: "\n")
        guard lines.first == "---", let closing = lines.dropFirst().firstIndex(of: "---") else {
            throw HabitError.missingFrontmatter(path)
        }
        return try HabitsBlock.locate(in: lines, closingIndex: closing)
    }
}

/// The `habits:` map's position and entries inside a frontmatter's lines.
struct HabitsBlock {
    enum Value: Equatable {
        case number(Int)
        case other
    }

    struct Entry {
        let lineIndex: Int
        let value: Value
    }

    let headerIndex: Int?
    let isEmptyFlow: Bool
    let indent: String
    let entries: [String: Entry]
    let endIndex: Int

    static func locate(in lines: [String], closingIndex: Int) throws -> HabitsBlock {
        guard let header = lines[1..<closingIndex].firstIndex(where: { $0.hasPrefix("habits:") }) else {
            return HabitsBlock(headerIndex: nil, isEmptyFlow: false, indent: "  ", entries: [:], endIndex: closingIndex)
        }
        let inline = lines[header].dropFirst("habits:".count).trimmingCharacters(in: .whitespaces)
        guard inline.isEmpty || inline == "{}" else { throw HabitError.unsupportedHabitsBlock(lines[header]) }
        let end = lines[(header + 1)..<closingIndex].firstIndex { !$0.hasPrefix(" ") } ?? closingIndex
        let childIndent = Self.indent(of: lines[(header + 1)..<end].first)
        let found = try Self.entries(in: lines, body: (header + 1)..<end, indent: childIndent)
        return HabitsBlock(headerIndex: header, isEmptyFlow: inline == "{}", indent: childIndent, entries: found, endIndex: end)
    }

    /// Replaces the habit's line, or adds it, creating the block when the note has none.
    func write(_ line: String, for name: String, into lines: inout [String]) throws {
        let indented = indent + line
        guard let header = headerIndex else { return lines.insert(contentsOf: ["habits:", indented], at: endIndex) }
        if isEmptyFlow {
            lines[header] = "habits:"
            return lines.insert(indented, at: header + 1)
        }
        guard let entry = entries[name] else { return lines.insert(indented, at: endIndex) }
        guard case .number = entry.value else { throw HabitError.nonNumericHabit(name) }
        lines[entry.lineIndex] = indented
    }

    static func indent(of firstBodyLine: String?) -> String {
        firstBodyLine.map { String($0.prefix { $0 == " " }) } ?? "  "
    }

    static func entries(in lines: [String], body: Range<Int>, indent: String) throws -> [String: Entry] {
        var entries: [String: Entry] = [:]
        for index in body where isDirectChild(lines[index], indent: indent) {
            let (key, value) = try parseEntry(lines[index].dropFirst(indent.count))
            entries[key] = Entry(lineIndex: index, value: value)
        }
        return entries
    }

    static func isDirectChild(_ line: String, indent: String) -> Bool {
        line.hasPrefix(indent) && !line.dropFirst(indent.count).hasPrefix(" ")
    }

    static func parseEntry(_ line: Substring) throws -> (String, Value) {
        guard let colon = line.firstIndex(of: ":") else { throw HabitError.unsupportedHabitsBlock(String(line)) }
        let key = String(line[..<colon])
        guard !key.isEmpty, key.allSatisfy({ $0.isLetter || $0.isNumber || $0 == "_" || $0 == "-" }) else {
            throw HabitError.unsupportedHabitsBlock(String(line))
        }
        let raw = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
        return (key, Int(raw).map(Value.number) ?? .other)
    }
}
