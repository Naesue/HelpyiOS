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
        .description("Ta journée, tes tâches en retard, sans heure et à continuer.")
        .supportedFamilies([.systemLarge])
        .contentMarginsDisabled()
    }
}

/// Her day as Helpy last published it, redrawn every quarter hour until midnight so the now line
/// moves without a reload. It asks for a new day each hour, for what Obsidian published since, and
/// at midnight, for the new day; a tap reloads at once. Right after a done, the ticked task shows
/// crossed out on the day she ticked it in, then Helpy's new day takes its place and the row leaves.
struct AgendaTileProvider: TimelineProvider {
    /// How long a done tap's record stays worth crossing out: the reload follows the tap at once.
    static let finishFreshFor: TimeInterval = 10
    /// How long the crossed-out row shows before it leaves.
    static let crossedOutFor: TimeInterval = 1.5

    func placeholder(in context: Context) -> AgendaEntry {
        AgendaEntry(date: Date(), state: .loaded(AgendaTile(refreshedAt: Date(), blocks: [], late: [], noHour: [], continuing: [], crossedOut: nil)), notices: [])
    }

    func getSnapshot(in context: Context, completion: @escaping (AgendaEntry) -> Void) {
        completion(Self.load(at: Date()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<AgendaEntry>) -> Void) {
        let entries = Self.entries(at: Date())
        let inAnHour = entries[0].date.addingTimeInterval(60 * 60)
        completion(Timeline(entries: entries, policy: .after(min(inAnHour, entries[0].nextMidnight))))
    }

    /// Her day each quarter hour, after the crossed-out task of a done tap just made. Both tiles
    /// are built before they are dated, so the crossed-out one shows its full time however long
    /// the boots took.
    static func entries(at now: Date) -> [AgendaEntry] {
        let finished: FinishedTask?
        do {
            finished = try SharedContainer.current().takeFinishedTask(at: now, freshFor: finishFreshFor)
        } catch {
            return [AgendaEntry(date: now, state: .failed(HelpyError.describe(error)), notices: [])]
        }
        guard let finished else { return load(at: now).redrawn(every: 15 * 60, count: 24 * 4) }
        let tiles = DayEntry.load(at: now) { vault, _ in
            let fields = try vault.fields()
            return (crossedOut: try AgendaTile(day: finished.dayBefore(), fields: fields, crossedOut: finished.path),
                    after: try AgendaTile(day: vault.day(on: now), fields: fields, crossedOut: nil))
        }
        let shown = Date()
        return [tiles.map(at: shown) { $0.crossedOut }]
            + tiles.map(at: shown.addingTimeInterval(crossedOutFor)) { $0.after }.redrawn(every: 15 * 60, count: 24 * 4)
    }

    static func load(at now: Date) -> AgendaEntry {
        AgendaEntry.load(at: now) { vault, _ in try AgendaTile(day: vault.day(on: now), fields: vault.fields(), crossedOut: nil) }
    }
}

typealias AgendaEntry = DayEntry<AgendaTile>

/// Her day as the large tile draws it, every list in Helpy's order.
struct AgendaTile {
    let refreshedAt: Date
    let blocks: [AgendaBlock]
    let late: [AgendaRow]
    let noHour: [AgendaRow]
    let continuing: [AgendaRow]
    /// The note of the task a done tap just finished, drawn crossed out.
    let crossedOut: String?
}

extension AgendaTile {
    init(day: HelpyDay, fields: TaskFields, crossedOut: String?) throws {
        self.init(
            refreshedAt: day.refreshedAt,
            blocks: try day.timeline.map { AgendaBlock(item: try AgendaItem($0.item, fields), start: $0.start, end: $0.end, column: $0.column, columnCount: $0.columnCount) },
            late: try day.late.map { AgendaRow(item: .task(try TileTask($0.task, fields)), daysLate: $0.daysLate) },
            noHour: try day.noHour.map { AgendaRow(item: try AgendaItem($0, fields), daysLate: nil) },
            continuing: try day.continuing.map { AgendaRow(item: .task(try TileTask($0, fields)), daysLate: nil) },
            crossedOut: crossedOut)
    }
}

/// A task, which the tile can complete, start and open, or a calendar event, which it only shows.
enum AgendaItem {
    case task(TileTask)
    case event(path: String, name: String, colour: Color)

    init(_ item: DayItem, _ fields: TaskFields) throws {
        switch item {
        case .task(let task), .due(let task): self = .task(try TileTask(task, fields))
        case .event(let event): self = .event(path: event.path, name: event.name, colour: try CalendarColour.of(event))
        }
    }

    /// Its note: who it is from one redraw to the next, so a row that left slides out.
    var path: String {
        switch self {
        case .task(let task): return task.path
        case .event(let path, _, _): return path
        }
    }

    var name: String {
        switch self {
        case .task(let task): return task.name
        case .event(_, let name, _): return name
        }
    }

    /// The card's cap and wash: the task's face colour, or the calendar's.
    var colour: Color {
        switch self {
        case .task(let task): return task.colours.face
        case .event(_, _, let colour): return colour
        }
    }
}

/// A block of the timeline, in minutes since midnight, in its column of the `columnCount` its
/// overlapping blocks share.
struct AgendaBlock {
    let item: AgendaItem
    let start: Int
    let end: Int
    let column: Int
    let columnCount: Int
}

/// A row of « En retard » (with its days late), « Sans heure » or « Continuer ».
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
