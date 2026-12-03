import HelpyCore
import SwiftUI
import WidgetKit

/// Both task tiles under one kind, small and large. A tap on a tile reloads every widget of its
/// kind at once (`interaction-immediate`), while a reload asked for another kind waits for
/// WidgetKit's schedule: on her iPhone, 2026-12-03, a start on the agenda redrew the small tile
/// 17 s later (15:04:23 → 15:04:40). One kind keeps the two tiles in step.
struct TaskWidget: Widget {
    static let kind = HelpyWidgetKind.tasks.rawValue

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: Self.kind, provider: TaskWidgetProvider()) { entry in
            TaskWidgetView(entry: entry)
        }
        .configurationDisplayName("Tâches")
        .description("Petit : ta tâche en cours, ou celle que tu choisis. Grand : l’agenda de ta journée.")
        .supportedFamilies([.systemSmall, .systemLarge])
        .contentMarginsDisabled()
    }
}

/// What a task tile draws: the small one's task or the large one's day.
enum TaskWidgetEntry: TimelineEntry {
    case small(TaskTileEntry)
    case agenda(AgendaEntry)

    var date: Date {
        switch self {
        case .small(let entry): entry.date
        case .agenda(let entry): entry.date
        }
    }
}

/// Her day as Helpy last published it, redrawn each minute for an hour: the running total, the
/// countdown and the agenda's now line move without a reload. It loads again after the hour, for
/// what Obsidian published since, or at midnight when that comes first; a tap reloads at once.
struct TaskWidgetProvider: TimelineProvider {
    func placeholder(in context: Context) -> TaskWidgetEntry {
        context.family == .systemLarge
            ? .agenda(AgendaEntry(date: Date(), state: .loaded(AgendaTile(refreshedAt: Date(), blocks: [], sections: [], running: [])), notices: []))
            : .small(TaskTileEntry(date: Date(), state: .loaded(.nothingToSuggest), notices: []))
    }

    func getSnapshot(in context: Context, completion: @escaping (TaskWidgetEntry) -> Void) {
        completion(Self.timeline(for: context.family, at: Date()).entries[0])
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<TaskWidgetEntry>) -> Void) {
        completion(Self.timeline(for: context.family, at: Date()))
    }

    static func timeline(for family: WidgetFamily, at now: Date) -> Timeline<TaskWidgetEntry> {
        family == .systemLarge
            ? hourOf(AgendaEntry.load(at: now) { vault, _ in try AgendaTile(day: vault.day(on: now)) }, TaskWidgetEntry.agenda)
            : hourOf(TaskTileEntry.load(at: now) { try SmallTile.pick(from: $0, in: $1, at: now) }, TaskWidgetEntry.small)
    }

    private static func hourOf<Content>(_ entry: DayEntry<Content>, _ wrap: (DayEntry<Content>) -> TaskWidgetEntry) -> Timeline<TaskWidgetEntry> {
        let timeline = entry.timeline(redrawnEvery: 60, count: 60, reloadAfter: 60 * 60)
        return Timeline(entries: timeline.entries.map(wrap), policy: timeline.policy)
    }
}

struct TaskWidgetView: View {
    let entry: TaskWidgetEntry

    var body: some View {
        switch entry {
        case .small(let small):
            SmallTaskTileView(entry: small)
                .containerBackground(for: .widget) { SmallTaskTileView.Background(entry: small) }
        case .agenda(let agenda):
            AgendaTileView(entry: agenda)
                .containerBackground(Palette.paper, for: .widget)
                .widgetURL(ObsidianLink.today.url)
        }
    }
}
