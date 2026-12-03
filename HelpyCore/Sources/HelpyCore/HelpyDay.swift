import Foundation

/// Her day as Helpy published it in `_app/tasks-index.json`'s `day` (Helpy's
/// `vault/_app/sidecar-schema.md`): every list in Helpy's order, each path joined to its task
/// or event row, each task with the importance level Helpy published on its item. Helpy placed,
/// ordered and dated every item; this side filters and sorts nothing. A `today` that is not the
/// device's date still reads: `TaskVault.day(on:)` has Helpy republish it.
public struct HelpyDay: Equatable, Sendable {
    /// `YYYY-MM-DD`, the date Helpy built this day for.
    public let today: String
    /// When Helpy last computed the day: a status change since then is not in it.
    public let refreshedAt: Date
    /// Paths of her tasks whose chrono is open, the newest started first.
    public let running: [String]
    /// Obsidian's « en cours » band, in its order: every `doing` task of hers, chrono open or not.
    public let enCours: [EnCoursTask]
    /// The « ⏱️ Time Entry » picker's list, in the Today view's order.
    public let next: [NextTask]
    public let timeline: [TimelineBlock]
    /// The Agenda band's events, then the Today view's today section.
    public let noHour: [DayItem]
    /// The Today view's « En retard ».
    public let late: [LateTask]
    /// The Today view's « Continuer ».
    public let continuing: [ContinuingTask]
}

public struct DayTask: Equatable, Sendable {
    public let path: String
    public let name: String
    /// The level her task rows tint it with, as Helpy published it on the day's item
    /// (`TaskFieldRules.importance`), a note without `importance` included.
    public let importance: Int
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
}

/// A block of the Agenda's grid. Minutes count from local midnight of `HelpyDay.today`.
public struct TimelineBlock: Equatable, Sendable {
    public let item: DayItem
    /// The drawn block, which Helpy stretches to 25 minutes at least.
    public let start: Int
    public let end: Int
    /// The minutes the item really spans, cut at midnight: what its label shows.
    public let labelStart: Int
    public let labelEnd: Int
    /// Its column among the `columnCount` its overlapping blocks share.
    public let column: Int
    public let columnCount: Int
    /// For a task, the minute from which Helpy counts it as missed (`AgendaDayRules.missedFrom`);
    /// nil for an event, and for a task done or one she is on.
    public let lateAt: Int?
}

/// A task of the « en cours » band, with what the band's pill shows for it.
public struct EnCoursTask: Equatable, Sendable {
    public let task: DayTask
    public let chrono: EnCoursChrono
}

public enum EnCoursChrono: Equatable, Sendable {
    /// Counting from `openStart`, over `closedTotalMs` of closed sessions.
    case open(openStart: Date, closedTotalMs: Int)
    /// Paused, standing still at the band's « Temps passé » of the task and every task under it.
    case paused(workedMinutes: Double)
    /// No chrono at all, as for a task she set `doing` by hand: the band's « — ».
    case notStarted
}

public struct NextTask: Equatable, Sendable {
    public let task: DayTask
    /// Minutes from midnight of its timed block today, nil when it has none.
    public let start: Int?
    /// Nil when it is not late.
    public let daysLate: Int?
    /// The Today view's section its root sits in, nil for one the view does not show.
    public let section: TodaySection?
    /// In « En retard », the label of its root's lateness block (« hier », « 2–3 jours »).
    public let lateBlock: String?
    /// The date pills her row shows in the Today view, in Helpy's order.
    public let pills: [RowPill]
}

/// A section of the Today view.
public enum TodaySection: String, Decodable, Sendable {
    case late, today
    case continuing = "continue"
}

/// A pill of her task row as Helpy draws it.
public struct RowPill: Equatable, Decodable, Sendable {
    /// The SF Symbol the pill draws.
    public let icon: String
    public let label: String
    /// Its `$pill-variants` tier.
    public let tier: String
}

public struct LateTask: Equatable, Sendable {
    public let task: DayTask
    public let daysLate: Int
}

/// A task of the Today view's « Continuer »: scheduled before today, due today or later.
public struct ContinuingTask: Equatable, Sendable {
    public let task: DayTask
    /// Her row's DURING pill as Helpy words it: « 3 jours », « Dernier jour ».
    public let duringLabel: String
    /// That pill's `$pill-variants` tier, `formatDatePhrase`'s: `fresh`, `cool` or `frost`.
    public let duringTier: String
}

extension HelpyDay {
    init(_ payload: Sidecar.DayPayload) throws {
        guard let day = payload.day else { throw HelpyError.dayNotPublished }
        let rows = DayRows(tasks: payload.tasks, events: payload.events)
        today = payload.today
        refreshedAt = try IndexDate.parse(payload.refreshedAt, field: "refreshedAt")
        running = day.running
        enCours = try day.enCours.map { try rows.enCours($0) }
        next = try day.next.map {
            NextTask(task: try rows.task($0.path, importance: $0.importance), start: $0.start, daysLate: $0.daysLate, section: $0.section,
                     lateBlock: $0.lateBlock, pills: $0.pills)
        }
        timeline = try day.timeline.map {
            TimelineBlock(item: try rows.item($0.kind, $0.path, importance: $0.importance), start: $0.start, end: $0.end, labelStart: $0.labelStart,
                          labelEnd: $0.labelEnd, column: $0.col, columnCount: $0.n, lateAt: $0.lateAt)
        }
        noHour = try day.noHour.map { try rows.item($0.kind, $0.path, importance: $0.importance) }
        late = try day.late.map { LateTask(task: try rows.task($0.path, importance: $0.importance), daysLate: $0.daysLate) }
        continuing = try day.continuing.map { try rows.continuing($0) }
    }
}

/// The index's rows, found by the paths `day` names.
struct DayRows {
    let tasks: [TaskRow]
    let events: [EventRow]

    /// A task item carries the importance Helpy published for it; an event has none.
    func item(_ kind: DaySection.Kind, _ path: String, importance: Int?) throws -> DayItem {
        switch kind {
        case .task:
            guard let importance else { throw HelpyError.dayImportanceMissing(path) }
            return .task(try task(path, importance: importance))
        case .event: return .event(DayEvent(try indexRow(path, in: events)))
        }
    }

    func task(_ path: String, importance: Int) throws -> DayTask {
        DayTask(try indexRow(path, in: tasks), importance: importance)
    }

    func enCours(_ item: DaySection.EnCours) throws -> EnCoursTask {
        let task = try task(item.path, importance: item.importance)
        guard item.isChronoOpen else { return EnCoursTask(task: task, chrono: item.workedMinutes.map(EnCoursChrono.paused(workedMinutes:)) ?? .notStarted) }
        return EnCoursTask(task: task, chrono: try openChrono(of: item.path))
    }

    func continuing(_ item: DaySection.Continuing) throws -> ContinuingTask {
        let row = try indexRow(item.path, in: tasks)
        return ContinuingTask(task: DayTask(row, importance: item.importance), duringLabel: item.duringLabel, duringTier: item.duringTier)
    }

    /// A row a status patch appended has no chrono fields until the next full refresh.
    private func openChrono(of path: String) throws -> EnCoursChrono {
        let row = try indexRow(path, in: tasks)
        guard let openStart = row.openStart, let closedTotalMs = row.closedTotalMs else { throw HelpyError.chronoNotComputed(row.name) }
        return .open(openStart: try IndexDate.parse(openStart, field: "_openStart"), closedTotalMs: closedTotalMs)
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
    init(_ row: TaskRow, importance: Int) {
        self.init(path: row.path, name: row.name, importance: importance, status: row.status)
    }
}

/// A `tasks[]` row: the fields the tiles read, out of the frontmatter spread and Helpy's `_*` ones.
struct TaskRow: Decodable, IndexRow {
    let path: String
    let name: String
    let status: String
    let openStart: String?
    let closedTotalMs: Int?

    enum CodingKeys: String, CodingKey {
        case path, name, status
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
        case task, event
    }

    struct Placed: Decodable {
        let path: String
        let kind: Kind
        let start: Int
        let end: Int
        let labelStart: Int
        let labelEnd: Int
        let col: Int
        let n: Int
        /// A task's alone, as is `lateAt`.
        let importance: Int?
        let lateAt: Int?
    }

    struct Banded: Decodable {
        let path: String
        let kind: Kind
        /// A task's alone.
        let importance: Int?
    }

    struct Late: Decodable {
        let path: String
        let daysLate: Int
        let importance: Int
    }

    struct Continuing: Decodable {
        let path: String
        let importance: Int
        let duringLabel: String
        let duringTier: String
    }

    struct Next: Decodable {
        let path: String
        let start: Int?
        let daysLate: Int?
        let importance: Int
        let section: TodaySection?
        let lateBlock: String?
        let pills: [RowPill]
    }

    struct EnCours: Decodable {
        let path: String
        let importance: Int
        let isChronoOpen: Bool
        /// Helpy's `_pausedWorkedMinutes`, which a time entry's `duration` can make fractional.
        let workedMinutes: Double?
    }

    let timeline: [Placed]
    let noHour: [Banded]
    let late: [Late]
    let continuing: [Continuing]
    let next: [Next]
    let running: [String]
    let enCours: [EnCours]

    enum CodingKeys: String, CodingKey {
        case timeline, noHour, late, next, running, enCours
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
