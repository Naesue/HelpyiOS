import Foundation
@testable import HabitCore

enum Fixtures {
    static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Paris")!
        return calendar
    }()

    static func date(_ year: Int, _ month: Int, _ day: Int, _ hour: Int = 12, _ minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
    }

    /// Same shape as Helpy's `shared/config/journal.config.js`.
    static let journalConfig = """
    const CONFIG = {
      JOURNAL_BASE: "Journal",
      MOIS_FR: [
        "janvier", "février", "mars", "avril", "mai", "juin",
        "juillet", "août", "septembre", "octobre", "novembre", "décembre",
      ],
      CURRENT_PATH: "Current.md",
    };
    """

    static let layout = JournalLayout(
        base: "Journal",
        monthNames: ["janvier", "février", "mars", "avril", "mai", "juin",
                     "juillet", "août", "septembre", "octobre", "novembre", "décembre"]
    )

    static let definitionsJSON = """
    [
      {"name": "reading", "icon": "📖", "count": 2, "frequency": "daily"},
      {"name": "stretch", "icon": "🧘", "count": 2, "frequency": "weekly"},
      {"name": "cards", "icon": "🃏", "count": 1, "auto": true, "day_start_hour": 4}
    ]
    """

    static let sidecar = #"{"schema": 2, "generatedAt": "2026-12-02T22:26:08.712Z", "habits": {"definitions": \#(definitionsJSON), "progress": {}}}"#

    static func definition(_ json: String) throws -> HabitDefinition {
        try JSONDecoder().decode(HabitDefinition.self, from: Data(json.utf8))
    }

    static func note(habits: [String]) -> String {
        (["---", "type: journal", "habits:"] + habits.map { "  " + $0 } + ["---", "Body"]).joined(separator: "\n")
    }

    /// A throwaway vault on disk with the sidecar, the journal config and the given notes.
    static func vault(notes: [String: String]) throws -> (HabitVault, URL) {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let files = [HabitVault.sidecarPath: sidecar, JournalLayout.configPath: journalConfig].merging(notes) { $1 }
        for (path, text) in files {
            let url = root.appendingPathComponent(path)
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try text.write(to: url, atomically: true, encoding: .utf8)
        }
        return (HabitVault(root: root, calendar: calendar), root)
    }
}
