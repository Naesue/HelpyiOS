import Foundation

/// Her day as Helpy published it in `_app/.sidecar/tasks-index.json`'s `day` (Helpy's
/// `vault/_app/sidecar-schema.md`): every list in Helpy's order, each path joined to its task
/// or event row. Helpy placed, ordered and dated every item; this side filters and sorts
/// nothing. A `today` that is not the device's date still reads: the tile decides.
public struct HelpyDay: Equatable, Sendable {
    /// `YYYY-MM-DD`, the date Helpy built this day for.
    public let today: String
    /// When Helpy last computed the day: a status change since then is not in it.
    public let refreshedAt: Date
    /// Tasks whose chrono runs, the newest started first.
    public let running: [RunningTask]
    /// The « ⏱️ Time Entry » picker's list.
    public let next: [NextTask]
    public let timeline: [TimelineBlock]
    /// The Agenda band's events, then Aujourd'hui's today section.
    public let noHour: [DayItem]
    public let late: [LateTask]
    /// Aujourd'hui's « Continuer », in Helpy's order: the nearest deadline first.
    public let continuing: [DayTask]
}

public struct DayTask: Equatable, Sendable {
    public let path: String
    public let name: String
    /// Absent when the note has none: Helpy's rules, not this side, say what that means.
    public let importance: Int?
    public let status: String
}

public struct DayEvent: Equatable, Sendable {
    public let path: String
    public let name: String
    /// The note's `_calendarColor` as Helpy synced it (`#rrggbb`), nil when it has none.
    public let calendarColor: String?
}

public enum DayItem: Equatable, Sendable {
    case task(DayTask)
    case event(DayEvent)
    /// A deadline falling today on a task scheduled another day.
    case due(DayTask)
}

/// A block of the Agenda's grid. Minutes count from local midnight of `HelpyDay.today`.
public struct TimelineBlock: Equatable, Sendable {
    public let item: DayItem
    public let start: Int
    public let end: Int
    /// Its column among the `columnCount` its overlapping blocks share.
    public let column: Int
    public let columnCount: Int
}

public struct RunningTask: Equatable, Sendable {
    public let task: DayTask
    public let openStart: Date
    /// Closed sessions only: the open one adds `now - openStart`.
    public let closedTotalMs: Int
}

public struct NextTask: Equatable, Sendable {
    public let task: DayTask
    /// Minutes from midnight of its timed block today, nil when it has none.
    public let start: Int?
    /// Nil when it is not late.
    public let daysLate: Int?
}

public struct LateTask: Equatable, Sendable {
    public let task: DayTask
    public let daysLate: Int
}

extension HelpyDay {
    init(_ payload: Sidecar.Payload) throws {
        guard let day = payload.day else { throw HelpyError.dayNotPublished }
        let rows = DayRows(tasks: payload.tasks, events: payload.events)
        today = payload.today
        refreshedAt = try IndexDate.parse(payload.refreshedAt, field: "refreshedAt")
        running = try day.running.map { try rows.running($0) }
        next = try day.next.map { NextTask(task: try rows.task($0.path), start: $0.start, daysLate: $0.daysLate) }
        timeline = try day.timeline.map {
            TimelineBlock(item: try rows.item($0.kind, $0.path), start: $0.start, end: $0.end, column: $0.col, columnCount: $0.n)
        }
        noHour = try day.noHour.map { try rows.item($0.kind, $0.path) }
        late = try day.late.map { LateTask(task: try rows.task($0.path), daysLate: $0.daysLate) }
        continuing = try day.continuing.map { try rows.task($0.path) }
    }
}

/// The index's rows, found by the paths `day` names.
struct DayRows {
    let tasks: [TaskRow]
    let events: [EventRow]

    func item(_ kind: DaySection.Kind, _ path: String) throws -> DayItem {
        switch kind {
        case .task: return .task(try task(path))
        case .due: return .due(try task(path))
        case .event: return .event(DayEvent(try indexRow(path, in: events)))
        }
    }

    func task(_ path: String) throws -> DayTask {
        DayTask(try indexRow(path, in: tasks))
    }

    /// A row a status patch appended has no chrono fields until the next full refresh.
    func running(_ path: String) throws -> RunningTask {
        let row = try indexRow(path, in: tasks)
        guard let openStart = row.openStart, let closedTotalMs = row.closedTotalMs else { throw HelpyError.chronoNotComputed(row.name) }
        return RunningTask(task: DayTask(row), openStart: try IndexDate.parse(openStart, field: "_openStart"), closedTotalMs: closedTotalMs)
    }

    private func indexRow<Row: IndexRow>(_ path: String, in rows: [Row]) throws -> Row {
        guard let row = rows.first(where: { $0.path == path }) else { throw HelpyError.dayRowMissing(path) }
        return row
    }
}

protocol IndexRow {
    var path: String { get }
}

extension DayTask {
    init(_ row: TaskRow) {
        self.init(path: row.path, name: row.name, importance: row.importance, status: row.status)
    }
}

/// A `tasks[]` row: the fields the tiles read, out of the frontmatter spread and Helpy's `_*` ones.
struct TaskRow: Decodable, IndexRow {
    let path: String
    let name: String
    let importance: Int?
    let status: String
    let openStart: String?
    let closedTotalMs: Int?

    enum CodingKeys: String, CodingKey {
        case path, name, importance, status
        case openStart = "_openStart"
        case closedTotalMs = "_closedTotalMs"
    }
}

extension DayEvent {
    init(_ row: EventRow) {
        self.init(path: row.path, name: row.name, calendarColor: row.calendarColor)
    }
}

struct EventRow: Decodable, IndexRow {
    let path: String
    let name: String
    let calendarColor: String?

    enum CodingKeys: String, CodingKey {
        case path, name
        case calendarColor = "_calendarColor"
    }
}

/// The index's `day` section, as `DaySidecarCollector` writes it.
struct DaySection: Decodable {
    enum Kind: String, Decodable {
        case task, event, due
    }

    struct Placed: Decodable {
        let path: String
        let kind: Kind
        let start: Int
        let end: Int
        let col: Int
        let n: Int
    }

    struct Banded: Decodable {
        let path: String
        let kind: Kind
    }

    struct Late: Decodable {
        let path: String
        let daysLate: Int
    }

    struct Next: Decodable {
        let path: String
        let start: Int?
        let daysLate: Int?
    }

    struct Continuing: Decodable {
        let path: String
    }

    let timeline: [Placed]
    let noHour: [Banded]
    let late: [Late]
    let next: [Next]
    let running: [String]
    let continuing: [Continuing]

    enum CodingKeys: String, CodingKey {
        case timeline, noHour, late, next, running
        case continuing = "continue"
    }
}

/// ISO 8601 times in the index. `_openStart` is the time entry's own `start:` as she or Helpy
/// wrote it, so it comes with or without milliseconds, in UTC or with an offset.
enum IndexDate {
    static func parse(_ text: String, field: String) throws -> Date {
        let formatter = ISO8601DateFormatter()
        let forms: [ISO8601DateFormatter.Options] = [[.withInternetDateTime, .withFractionalSeconds], .withInternetDateTime]
        for options in forms {
            formatter.formatOptions = options
            if let date = formatter.date(from: text) { return date }
        }
        throw HelpyError.indexDateUnreadable(field: field, value: text)
    }
}
