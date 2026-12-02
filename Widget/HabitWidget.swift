import HabitCore
import SwiftUI
import WidgetKit

@main
struct HabitWidgetBundle: WidgetBundle {
    var body: some Widget {
        HabitWidget()
    }
}

struct HabitWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "HabitWidget", provider: HabitProvider()) { entry in
            HabitWidgetView(entry: entry)
                .containerBackground(Palette.background, for: .widget)
        }
        .configurationDisplayName("Habitudes")
        .description("Tes habitudes du jour, cochées d’un tap.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
        .contentMarginsDisabled()
    }
}

struct HabitProvider: TimelineProvider {
    func placeholder(in context: Context) -> HabitEntry {
        HabitEntry(date: Date(), state: .loaded([]), tapFailure: nil)
    }

    func getSnapshot(in context: Context, completion: @escaping (HabitEntry) -> Void) {
        completion(HabitEntry.load(at: Date()))
    }

    /// Taps reload the widget at once, so the timeline only covers changes made
    /// elsewhere (Obsidian, the PC) and the day turning over at midnight.
    func getTimeline(in context: Context, completion: @escaping (Timeline<HabitEntry>) -> Void) {
        let entry = HabitEntry.load(at: Date())
        completion(Timeline(entries: [entry], policy: .after(Self.nextRefresh(after: entry.date))))
    }

    static func nextRefresh(after now: Date) -> Date {
        let midnight = Calendar.current.date(byAdding: .day, value: 1, to: Calendar.current.startOfDay(for: now))!
        return min(now.addingTimeInterval(30 * 60), midnight)
    }
}

struct HabitEntry: TimelineEntry {
    enum State {
        case loaded([HabitTile])
        case failed(String)
    }

    let date: Date
    let state: State
    let tapFailure: String?

    static func load(at now: Date) -> HabitEntry {
        do {
            let container = try SharedContainer.current()
            let progress = try container.withVault { try $0.progress(at: now) }
            return HabitEntry(date: now, state: .loaded(HabitTile.ordered(progress)), tapFailure: try container.lastTapFailure())
        } catch {
            return HabitEntry(date: now, state: .failed(HabitError.describe(error)), tapFailure: nil)
        }
    }
}

/// A habit as the grid shows it: its tone follows its place in Current.md, so the
/// colour stays put while finished habits move to the end.
struct HabitTile: Identifiable {
    let progress: HabitProgress
    let toneIndex: Int

    var id: String { progress.id }

    static func ordered(_ progress: [HabitProgress]) -> [HabitTile] {
        progress.enumerated()
            .map { HabitTile(progress: $0.element, toneIndex: $0.offset) }
            .sorted { ($0.progress.isComplete ? 1 : 0, $0.toneIndex) < ($1.progress.isComplete ? 1 : 0, $1.toneIndex) }
    }
}
