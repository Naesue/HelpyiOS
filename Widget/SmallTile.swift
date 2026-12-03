import HelpyCore
import os
import SwiftUI
import WidgetKit

typealias TaskTileEntry = DayEntry<SmallTile>

/// What a task tile draws from her day, or the red banner.
enum TileState<Content> {
    case loaded(Content)
    case failed(String)
}

/// A task tile's entry. Any failure, a refresh of Helpy's day that failed included, is the banner.
struct DayEntry<Content>: TimelineEntry {
    let date: Date
    let state: TileState<Content>
    /// The last task tap's failure and the signature's expiry warning.
    let notices: [String]

    static func load(at now: Date, _ draw: (TaskVault) throws -> Content) -> DayEntry {
        do {
            let container = try SharedContainer.current()
            let content = try container.withTaskVault(draw)
            let notices = [try container.lastTaskTapFailure(), SigningNotice.warning(at: now)].compactMap { $0 }
            HelpyLog.tiles.log("\(String(describing: Content.self), privacy: .public) loaded")
            return DayEntry(date: now, state: .loaded(content), notices: notices)
        } catch {
            let failure = HelpyError.describe(error)
            HelpyLog.tiles.error("\(String(describing: Content.self), privacy: .public) failed: \(failure, privacy: .public)")
            return DayEntry(date: now, state: .failed(failure), notices: [])
        }
    }

    /// The next local midnight, where the day Helpy published ends.
    var midnight: Date {
        Calendar.current.date(byAdding: .day, value: 1, to: Calendar.current.startOfDay(for: date))!
    }

    /// This entry redrawn every `step` seconds, `count` times, then a load after `interval`. Both
    /// stop at midnight, so the next day loads as it starts and `TaskVault.day(on:)` has Helpy
    /// republish it.
    func timeline(redrawnEvery step: TimeInterval, count: Int, reloadAfter interval: TimeInterval) -> Timeline<DayEntry> {
        Timeline(entries: redrawn(every: step, count: count), policy: .after(min(date.addingTimeInterval(interval), midnight)))
    }

    private func redrawn(every step: TimeInterval, count: Int) -> [DayEntry] {
        (0..<count).map { date.addingTimeInterval(Double($0) * step) }
            .filter { $0 < midnight }
            .map { DayEntry(date: $0, state: state, notices: notices) }
    }
}

/// A task as a tile draws it.
struct TileTask {
    let name: String
    let path: String
    /// The importance level Helpy published for it, the tint's index in `Palette.importance`.
    let level: Int

    var colours: Palette.Importance { Palette.importance[level] }
    var link: URL { ObsidianLink.task(at: path).url }
}

/// What the small tile shows: the « en cours » band's first task, else Helpy's next one
/// (`day.next`'s first). « Choisir » opens the app's list (`AppLink.chooseTask`).
enum SmallTile {
    /// `day.enCours[0]`, with how many more of her tasks are « en cours ».
    case enCours(TileTask, chrono: EnCoursChrono, othersDoing: Int)
    case suggested(TileTask, start: Date?, daysLate: Int?)
    /// Helpy's picker has nothing left for today.
    case nothingToSuggest

    static func pick(from vault: TaskVault, at now: Date) throws -> SmallTile {
        let day = try vault.day(on: now)
        if let doing = day.enCours.first {
            return .enCours(try TileTask(doing.task), chrono: doing.chrono, othersDoing: day.enCours.count - 1)
        }
        guard let first = day.next.first else { return .nothingToSuggest }
        return try suggested(first, at: now)
    }

    private static func suggested(_ next: NextTask, at now: Date) throws -> SmallTile {
        let start = next.start.map { Calendar.current.date(bySettingHour: $0 / 60, minute: $0 % 60, second: 0, of: now)! }
        return .suggested(try TileTask(next.task), start: start, daysLate: next.daysLate)
    }
}

extension TileTask {
    init(_ task: DayTask) throws {
        guard Palette.importance.indices.contains(task.importance) else {
            throw HelpyError.importanceOutsidePalette(name: task.name, level: task.importance)
        }
        self.init(name: task.name, path: task.path, level: task.importance)
    }
}
