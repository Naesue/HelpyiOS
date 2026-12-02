import Foundation

/// Where Helpy keeps its daily notes. Read from the vault's own `journal.config.js`,
/// so the folder layout is defined once, in Helpy, and never copied into this repo.
public struct JournalLayout: Equatable, Sendable {
    public static let configPath = "_app/CustomJS/src/shared/config/journal.config.js"

    let base: String
    let monthNames: [String]

    /// Reads `JOURNAL_BASE: "…"` and the twelve `MOIS_FR` names from the config's source.
    public static func parse(configSource: String) throws -> JournalLayout {
        guard let base = captures(#"JOURNAL_BASE:\s*"([^"]+)""#, in: configSource).first else {
            throw HabitError.journalConfigUnreadable("JOURNAL_BASE absent")
        }
        return JournalLayout(base: base, monthNames: try monthNames(in: configSource))
    }

    /// Port of `DateArithmetic.dailyNotePath`: `<base>/yyyy/mm-mois/dd-mm-yyyy.md`.
    public func dailyNotePath(for date: Date, calendar: Calendar) -> String {
        let year = calendar.component(.year, from: date)
        let month = calendar.component(.month, from: date)
        let mm = Self.twoDigits(month)
        let dd = Self.twoDigits(calendar.component(.day, from: date))
        return "\(base)/\(year)/\(mm)-\(monthNames[month - 1])/\(dd)-\(mm)-\(year).md"
    }

    /// Port of `HabitRules.weekDailyPaths`: Monday to Sunday of the week holding `date`.
    public func weekDailyPaths(containing date: Date, calendar: Calendar) -> [String] {
        Self.weekDates(containing: date, calendar: calendar).map { dailyNotePath(for: $0, calendar: calendar) }
    }

    /// Port of `DateArithmetic.weekDates`: weeks start on Monday, so Sunday closes one.
    static func weekDates(containing date: Date, calendar: Calendar) -> [Date] {
        let day = calendar.startOfDay(for: date)
        let daysSinceMonday = (calendar.component(.weekday, from: day) + 5) % 7
        let monday = calendar.date(byAdding: .day, value: -daysSinceMonday, to: day)!
        return (0..<7).map { calendar.date(byAdding: .day, value: $0, to: monday)! }
    }

    static func monthNames(in source: String) throws -> [String] {
        guard let list = captures(#"MOIS_FR:\s*\[([^\]]*)\]"#, in: source).first else {
            throw HabitError.journalConfigUnreadable("MOIS_FR absent")
        }
        let names = captures(#""([^"]+)""#, in: list)
        guard names.count == 12 else { throw HabitError.journalConfigUnreadable("MOIS_FR a \(names.count) mois") }
        return names
    }

    static func captures(_ pattern: String, in source: String) -> [String] {
        let regex = try! NSRegularExpression(pattern: pattern)
        let matches = regex.matches(in: source, range: NSRange(source.startIndex..., in: source))
        return matches.compactMap { Range($0.range(at: 1), in: source).map { String(source[$0]) } }
    }

    static func twoDigits(_ value: Int) -> String {
        value < 10 ? "0\(value)" : "\(value)"
    }
}
