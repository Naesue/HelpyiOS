import HelpyCore
import SwiftUI
import WidgetKit

struct SmallTaskWidget: Widget {
    static let kind = "SmallTaskWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: Self.kind, provider: TaskTileProvider()) { entry in
            SmallTaskTileView(entry: entry)
                .containerBackground(for: .widget) { SmallTaskTileView.Background(entry: entry) }
        }
        .configurationDisplayName("Tâche en cours")
        .description("Le chrono qui tourne, ou la tâche que Helpy te propose.")
        .supportedFamilies([.systemSmall])
        .contentMarginsDisabled()
    }
}

/// Her day as Helpy last published it, redrawn each minute for an hour: the running total and the
/// countdown move without a reload, and a tap reloads at once.
struct TaskTileProvider: TimelineProvider {
    func placeholder(in context: Context) -> TaskTileEntry {
        TaskTileEntry(date: Date(), state: .loaded(.nothingToSuggest), notices: [])
    }

    func getSnapshot(in context: Context, completion: @escaping (TaskTileEntry) -> Void) {
        completion(Self.load(at: Date()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<TaskTileEntry>) -> Void) {
        completion(Timeline(entries: Self.load(at: Date()).redrawn(every: 60, count: 60), policy: .atEnd))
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

/// A task tile's entry. Any failure, a day Helpy built for another date included, is the banner.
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
            return DayEntry(date: now, state: .loaded(content), notices: notices)
        } catch {
            return DayEntry(date: now, state: .failed(HelpyError.describe(error)), notices: [])
        }
    }

    /// Its content through `transform`, or its banner, shown at `date`.
    func map<Other>(at date: Date, _ transform: (Content) -> Other) -> DayEntry<Other> {
        switch state {
        case .loaded(let content): return DayEntry<Other>(date: date, state: .loaded(transform(content)), notices: notices)
        case .failed(let message): return DayEntry<Other>(date: date, state: .failed(message), notices: notices)
        }
    }

    /// This entry again every `step` seconds, `count` times, none past midnight: the next day
    /// needs Helpy's new day.
    func redrawn(every step: TimeInterval, count: Int) -> [DayEntry] {
        let midnight = Calendar.current.date(byAdding: .day, value: 1, to: Calendar.current.startOfDay(for: date))!
        return (0..<count).map { date.addingTimeInterval(Double($0) * step) }
            .filter { $0 < midnight }
            .map { DayEntry(date: $0, state: state, notices: notices) }
    }
}

extension TaskVault {
    /// Her day, refused when Helpy built it for another date than the device's.
    func day(on now: Date) throws -> HelpyDay {
        let day = try self.day()
        guard day.today == DayKey.of(now) else { throw HelpyError.dayNotToday }
        return day
    }
}

/// A task as the small tile draws it.
struct TileTask {
    let name: String
    let path: String
    /// Helpy's importance level, the tint's index in `Palette.importance`.
    let level: Int

    var colours: Palette.Importance { Palette.importance[level] }
    var link: URL { ObsidianLink.task(at: path).widgetURL }
}

/// What the small tile shows: the chrono started last, else the suggestion of Helpy's picker list.
enum SmallTile {
    case running(TileTask, openStart: Date, closedTotalMs: Int, othersRunning: Int)
    case suggested(TileTask, start: Date?, daysLate: Int?, position: Int, count: Int)
    /// Helpy's picker has nothing left for today.
    case nothingToSuggest

    static func pick(from vault: TaskVault, in container: SharedContainer, at now: Date) throws -> SmallTile {
        let day = try vault.day(on: now)
        let fields = try vault.fields()
        if let running = day.running.first {
            let task = try TileTask(running.task, fields)
            return .running(task, openStart: running.openStart, closedTotalMs: running.closedTotalMs, othersRunning: day.running.count - 1)
        }
        guard !day.next.isEmpty else { return .nothingToSuggest }
        let index = try container.suggestionIndex(for: day)
        let next = day.next[index]
        let start = next.start.map { Calendar.current.date(bySettingHour: $0 / 60, minute: $0 % 60, second: 0, of: now)! }
        return .suggested(try TileTask(next.task, fields), start: start, daysLate: next.daysLate, position: index, count: day.next.count)
    }
}

extension TileTask {
    init(_ task: DayTask, _ fields: TaskFields) throws {
        let level = try fields.importance(of: task)
        guard Palette.importance.indices.contains(level) else { throw HelpyError.importanceOutsidePalette(name: task.name, level: level) }
        self.init(name: task.name, path: task.path, level: level)
    }
}

/// The device's date as Helpy writes `today`.
enum DayKey {
    static func of(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: date)
    }
}
