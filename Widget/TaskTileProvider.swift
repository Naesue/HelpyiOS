import HelpyCore
import os
import SwiftUI
import WidgetKit

struct SmallTaskWidget: Widget {
    static let kind = HelpyWidgetKind.smallTask.rawValue

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: Self.kind, provider: TaskTileProvider()) { entry in
            SmallTaskTileView(entry: entry)
                .containerBackground(for: .widget) { SmallTaskTileView.Background(entry: entry) }
        }
        .configurationDisplayName("Tâche en cours")
        .description("Ta tâche en cours, ou celle que tu choisis dans la liste de Helpy.")
        .supportedFamilies([.systemSmall])
        .contentMarginsDisabled()
    }
}

/// Her day as Helpy last published it, redrawn each minute for an hour: the running total and the
/// countdown move without a reload. It loads again after the hour, or at midnight when that comes
/// first; a tap reloads at once.
struct TaskTileProvider: TimelineProvider {
    func placeholder(in context: Context) -> TaskTileEntry {
        TaskTileEntry(date: Date(), state: .loaded(.nothingToSuggest), notices: [])
    }

    func getSnapshot(in context: Context, completion: @escaping (TaskTileEntry) -> Void) {
        completion(Self.load(at: Date()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<TaskTileEntry>) -> Void) {
        completion(Self.load(at: Date()).timeline(redrawnEvery: 60, count: 60, reloadAfter: 60 * 60))
    }

    static func load(at now: Date) -> TaskTileEntry {
        TaskTileEntry.load(at: now) { try SmallTile.pick(from: $0, in: $1, at: now) }
    }
}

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

    static func load(at now: Date, _ draw: (TaskVault, SharedContainer) throws -> Content) -> DayEntry {
        do {
            let container = try SharedContainer.current()
            let content = try container.withTaskVault { try draw($0, container) }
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

/// What the small tile shows: the « en cours » band's first task, else the task she picked in
/// Helpy's list (`day.next`'s first until she picks), or that list while she picks.
enum SmallTile {
    /// `day.enCours[0]`, with how many more of her tasks are « en cours ».
    case enCours(TileTask, chrono: EnCoursChrono, othersDoing: Int)
    case suggested(TileTask, start: Date?, daysLate: Int?)
    /// « Choisir »: a page of `day.next`.
    case picking(PickerPage)
    /// Helpy's picker has nothing left for today.
    case nothingToSuggest

    static func pick(from vault: TaskVault, in container: SharedContainer, at now: Date) throws -> SmallTile {
        let day = try vault.day(on: now)
        // Read before the band: a picked task she started is dropped while it is « en cours ».
        let pick = try container.taskPick(for: day)
        if let doing = day.enCours.first {
            return .enCours(try TileTask(doing.task), chrono: doing.chrono, othersDoing: day.enCours.count - 1)
        }
        guard let first = day.next.first else { return .nothingToSuggest }
        if let page = pick.page { return .picking(PickerPage(try day.next.map { try TileTask($0.task) }, page: page)) }
        return try suggested(day.next.first { $0.task.path == pick.path } ?? first, at: now)
    }

    private static func suggested(_ next: NextTask, at now: Date) throws -> SmallTile {
        let start = next.start.map { Calendar.current.date(bySettingHour: $0 / 60, minute: $0 % 60, second: 0, of: now)! }
        return .suggested(try TileTask(next.task), start: start, daysLate: next.daysLate)
    }
}

/// A page of `day.next` while she picks, `rowsPerPage` titles: as many 44 pt rows as fit above
/// the ▼ and ✕ row. ▼ shows the next page, the first again after the last.
struct PickerPage {
    static let rowsPerPage = 2

    let tasks: [TileTask]
    /// From 0.
    let page: Int
    let pageCount: Int

    /// At least one page, empty when the list is.
    static func pageCount(of count: Int) -> Int {
        max(1, (count + rowsPerPage - 1) / rowsPerPage)
    }

    /// The page ▼ shows after `page`, in a list of `count` tasks.
    static func after(_ page: Int, count: Int) -> Int {
        (page + 1) % pageCount(of: count)
    }
}

extension PickerPage {
    /// The list as it is now: a page past its end, kept from a longer list, is its first again.
    init(_ next: [TileTask], page: Int) {
        let pageCount = Self.pageCount(of: next.count)
        let shown = page < pageCount ? page : 0
        self.init(tasks: Array(next.dropFirst(shown * Self.rowsPerPage).prefix(Self.rowsPerPage)), page: shown, pageCount: pageCount)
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
