import HelpyCore
import SwiftUI
import WidgetKit

struct AgendaWidget: Widget {
    static let kind = HelpyWidgetKind.agenda.rawValue

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: Self.kind, provider: AgendaTileProvider()) { entry in
            AgendaTileView(entry: entry)
                .containerBackground(Palette.paper, for: .widget)
        }
        .configurationDisplayName("Agenda du jour")
        .description("Ta journée, tes tâches en retard, celles de la journée et celles à continuer.")
        .supportedFamilies([.systemLarge])
        .contentMarginsDisabled()
    }
}

/// Her day as Helpy last published it, redrawn each minute for an hour: the now line moves and a
/// task turns missed at its minute without a reload. It loads again after the hour, for what
/// Obsidian published since, or at midnight when that comes first; a tap reloads at once.
struct AgendaTileProvider: TimelineProvider {
    func placeholder(in context: Context) -> AgendaEntry {
        AgendaEntry(date: Date(), state: .loaded(AgendaTile(refreshedAt: Date(), blocks: [], sections: [], running: [])), notices: [])
    }

    func getSnapshot(in context: Context, completion: @escaping (AgendaEntry) -> Void) {
        completion(Self.load(at: Date()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<AgendaEntry>) -> Void) {
        completion(Self.load(at: Date()).timeline(redrawnEvery: 60, count: 60, reloadAfter: 60 * 60))
    }

    static func load(at now: Date) -> AgendaEntry {
        AgendaEntry.load(at: now) { vault, _ in try AgendaTile(day: vault.day(on: now)) }
    }
}

typealias AgendaEntry = DayEntry<AgendaTile>

/// Her day as the large tile draws it, every list in Helpy's order.
struct AgendaTile {
    let refreshedAt: Date
    let blocks: [AgendaBlock]
    /// « En retard », « Dans la journée », « Continuer »: the Today view's sections, in its order.
    let sections: [AgendaSection]
    /// Her tasks whose chrono is open (`day.running`): their rows have no ▶.
    let running: Set<String>
}

extension AgendaTile {
    init(day: HelpyDay) throws {
        self.init(
            refreshedAt: day.refreshedAt,
            blocks: try day.timeline.map { try AgendaBlock($0) },
            sections: [
                .late(try day.late.map { AgendaRow(item: .task(try TileTask($0.task)), note: .daysLate($0.daysLate)) }),
                .today(try day.noHour.map { AgendaRow(item: try AgendaItem($0), note: nil) }),
                .continuing(try day.continuing.map { AgendaRow(item: .task(try TileTask($0.task)), note: $0.dueCountdown.map { .during(DuringLabel.of($0)) }) }),
            ],
            running: Set(day.running))
    }
}

/// A section of the list column, its caption and its rows.
struct AgendaSection {
    let title: String
    let ink: Color
    let rows: [AgendaRow]

    static func late(_ rows: [AgendaRow]) -> AgendaSection {
        AgendaSection(title: "En retard", ink: PaperInk.late, rows: rows)
    }

    static func today(_ rows: [AgendaRow]) -> AgendaSection {
        AgendaSection(title: "Dans la journée", ink: PaperInk.muted, rows: rows)
    }

    static func continuing(_ rows: [AgendaRow]) -> AgendaSection {
        AgendaSection(title: "Continuer", ink: PaperInk.muted, rows: rows)
    }
}

/// A task, which the tile can complete, start and open, or a calendar event, which it only shows.
enum AgendaItem {
    case task(TileTask)
    case event(path: String, name: String, colour: Color)

    init(_ item: DayItem) throws {
        switch item {
        case .task(let task): self = .task(try TileTask(task))
        case .event(let event): self = .event(path: event.path, name: event.name, colour: try CalendarColour.of(event))
        }
    }

    /// Its note's path, which names it in her day.
    var id: String {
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

    var isTask: Bool {
        if case .task = self { return true }
        return false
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
    /// For a task, the minute from which Helpy counts it as missed; nil when it never is.
    let lateAt: Int?

    var id: String { item.id }

    /// « 15:00 – 15:45 ».
    var rangeText: String {
        [labelStart, labelEnd].map { String(format: "%02d:%02d", $0 / 60, $0 % 60) }.joined(separator: " – ")
    }

    /// Its task, once Helpy's `lateAt` for it is at or before `minutes`: the tile compares Helpy's
    /// minute with the clock, nothing else.
    func missed(at minutes: Int) -> MissedTask? {
        guard case .task(let task) = item, let lateAt, lateAt <= minutes else { return nil }
        return MissedTask(task: task, start: labelStart)
    }
}

/// A task Helpy counts as missed, and the minute it was due to start.
struct MissedTask {
    let task: TileTask
    let start: Int

    /// « 9:00 ».
    var startText: String {
        String(format: "%d:%02d", start / 60, start % 60)
    }
}

extension AgendaBlock {
    init(_ block: TimelineBlock) throws {
        self.init(item: try AgendaItem(block.item), start: block.start, end: block.end, labelStart: block.labelStart, labelEnd: block.labelEnd,
                  column: block.column, columnCount: block.columnCount, lateAt: block.lateAt)
    }
}

/// A row of the list column, with what it says after its title.
struct AgendaRow {
    let item: AgendaItem
    let note: RowNote?

    var id: String { item.id }
}

enum RowNote {
    /// « 3 j » in « En retard ».
    case daysLate(Int)
    /// Its deadline in « Continuer », as `DuringLabel` words it.
    case during(String)
}

/// A « Continuer » task's deadline as her task row's « DURING » pill words Helpy's countdown
/// (`useDatePillState`'s `duringLabel`): « pendant 3 jours » reads « 3 jours », « dernier jour »
/// reads « Dernier jour ». The pill's colour is Helpy's `formatDatePhrase` tier, which the index
/// does not publish, so the tile draws it in the muted ink.
enum DuringLabel {
    static func of(_ countdown: String) -> String {
        let label = countdown.replacingOccurrences(of: #"^pendant\s+"#, with: "", options: [.regularExpression, .caseInsensitive])
        return label.prefix(1).uppercased() + label.dropFirst()
    }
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
