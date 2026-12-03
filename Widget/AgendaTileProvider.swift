import HelpyCore
import SwiftUI
import WidgetKit

struct AgendaWidget: Widget {
    static let kind = "AgendaWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: Self.kind, provider: AgendaTileProvider()) { entry in
            AgendaTileView(entry: entry)
                .containerBackground(Palette.paper, for: .widget)
        }
        .configurationDisplayName("Agenda du jour")
        .description("Ta journée, tes tâches en retard et celles sans heure.")
        .supportedFamilies([.systemLarge])
        .contentMarginsDisabled()
    }
}

/// Her day as Helpy last published it, redrawn every quarter hour until midnight so the now line
/// moves without a reload. It asks for a new day each hour, for what Obsidian published since; a
/// tap reloads at once.
struct AgendaTileProvider: TimelineProvider {
    func placeholder(in context: Context) -> AgendaEntry {
        AgendaEntry(date: Date(), state: .loaded(AgendaTile(refreshedAt: Date(), blocks: [], late: [], noHour: [])), notices: [])
    }

    func getSnapshot(in context: Context, completion: @escaping (AgendaEntry) -> Void) {
        completion(Self.load(at: Date()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<AgendaEntry>) -> Void) {
        let first = Self.load(at: Date())
        let entries = first.redrawn(every: 15 * 60, count: 24 * 4)
        completion(Timeline(entries: entries, policy: .after(first.date.addingTimeInterval(60 * 60))))
    }

    static func load(at now: Date) -> AgendaEntry {
        AgendaEntry.load(at: now) { vault, _ in try AgendaTile(day: vault.day(on: now), fields: vault.fields()) }
    }
}

typealias AgendaEntry = DayEntry<AgendaTile>

/// Her day as the large tile draws it, every list in Helpy's order.
struct AgendaTile {
    let refreshedAt: Date
    let blocks: [AgendaBlock]
    let late: [AgendaRow]
    let noHour: [AgendaRow]
}

extension AgendaTile {
    init(day: HelpyDay, fields: TaskFields) throws {
        self.init(
            refreshedAt: day.refreshedAt,
            blocks: try day.timeline.map {
                AgendaBlock(item: try AgendaItem($0.item, fields), start: $0.start, end: $0.end, labelStart: $0.labelStart, labelEnd: $0.labelEnd,
                            column: $0.column, columnCount: $0.columnCount)
            },
            late: try day.late.map { AgendaRow(item: .task(try TileTask($0.task, fields)), daysLate: $0.daysLate) },
            noHour: try day.noHour.map { AgendaRow(item: try AgendaItem($0, fields), daysLate: nil) })
    }
}

/// A task, which the tile can complete, start and open, or a calendar event, which it only shows.
enum AgendaItem {
    case task(TileTask)
    case event(name: String, colour: Color)

    init(_ item: DayItem, _ fields: TaskFields) throws {
        switch item {
        case .task(let task), .due(let task): self = .task(try TileTask(task, fields))
        case .event(let event): self = .event(name: event.name, colour: try CalendarColour.of(event))
        }
    }

    var name: String {
        switch self {
        case .task(let task): return task.name
        case .event(let name, _): return name
        }
    }

    var isTask: Bool {
        if case .task = self { return true }
        return false
    }

    /// The card's cap and wash: the task's face colour, or the calendar's.
    var colour: Color {
        switch self {
        case .task(let task): return task.colours.face
        case .event(_, let colour): return colour
        }
    }
}

/// A block of the timeline, in minutes since midnight, in its column of the `columnCount` its
/// overlapping blocks share. `start` and `end` place the block, which Helpy stretches to 25
/// minutes at least; `labelStart` and `labelEnd` are the minutes the item really spans.
struct AgendaBlock {
    let item: AgendaItem
    let start: Int
    let end: Int
    let labelStart: Int
    let labelEnd: Int
    let column: Int
    let columnCount: Int

    /// « 15:00 – 15:45 ».
    var rangeText: String {
        [labelStart, labelEnd].map { String(format: "%02d:%02d", $0 / 60, $0 % 60) }.joined(separator: " – ")
    }
}

/// A row of « En retard » (with its days late) or « Sans heure ».
struct AgendaRow {
    let item: AgendaItem
    let daysLate: Int?
}

/// The colour Helpy paints an event with: its calendar's, synced into `_calendarColor`. Helpy
/// falls back to the theme's accent, which the iPhone cannot read, so a missing one fails loud.
enum CalendarColour {
    static func of(_ event: DayEvent) throws -> Color {
        guard let text = event.calendarColor, text.count == 7, text.hasPrefix("#"), let hex = UInt32(text.dropFirst(), radix: 16) else {
            throw HelpyError.eventColourUnreadable(name: event.name, value: event.calendarColor)
        }
        return Color(hex: hex)
    }
}
