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
        completion(TaskTileEntry.load(at: Date()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<TaskTileEntry>) -> Void) {
        let first = TaskTileEntry.load(at: Date())
        let entries = Self.minutes(from: first.date).map { first.redrawn(at: $0) }
        completion(Timeline(entries: entries, policy: .atEnd))
    }

    /// Each minute of the next hour, none past midnight: the next day needs Helpy's new day.
    static func minutes(from now: Date) -> [Date] {
        let midnight = Calendar.current.date(byAdding: .day, value: 1, to: Calendar.current.startOfDay(for: now))!
        return (0..<60).map { now.addingTimeInterval(Double($0) * 60) }.filter { $0 < midnight }
    }
}

struct TaskTileEntry: TimelineEntry {
    enum State {
        case loaded(SmallTile)
        case failed(String)
    }

    let date: Date
    let state: State
    /// The last task tap's failure and the signature's expiry warning.
    let notices: [String]

    func redrawn(at date: Date) -> TaskTileEntry {
        TaskTileEntry(date: date, state: state, notices: notices)
    }

    static func load(at now: Date) -> TaskTileEntry {
        do {
            let container = try SharedContainer.current()
            let tile = try container.withTaskVault { try SmallTile.pick(from: $0, in: container, at: now) }
            let notices = [try container.lastTaskTapFailure(), SigningNotice.warning(at: now)].compactMap { $0 }
            return TaskTileEntry(date: now, state: .loaded(tile), notices: notices)
        } catch {
            return TaskTileEntry(date: now, state: .failed(HelpyError.describe(error)), notices: [])
        }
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
        let day = try vault.day()
        guard day.today == DayKey.of(now) else { throw HelpyError.dayNotToday }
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
