import AppIntents
import HelpyCore
import SwiftUI
import WidgetKit

/// The small task tile of `maquette.html` (`#petit-en-cours`, `#petit-rien-en-cours`,
/// `#petit-sans-heure`, `#petit-en-retard`): tinted by the task's importance, which stays light in
/// dark mode as Helpy's task rows do, so its inks do not follow the theme.
struct SmallTaskTileView: View {
    let entry: TaskTileEntry

    var body: some View {
        switch entry.state {
        case .failed(let message):
            FailureText(text: message)
        case .loaded(let tile):
            TileBody(tile: tile, date: entry.date, notice: entry.notices.isEmpty ? nil : entry.notices.joined(separator: " · "))
                .padding(16)
        }
    }

    /// The tile's tint, drawn by WidgetKit behind the content.
    struct Background: View {
        let entry: TaskTileEntry

        var body: some View {
            if case .loaded(let tile) = entry.state, let task = tile.task {
                Tint(colours: task.colours)
            } else {
                Palette.paper
            }
        }
    }
}

/// The base with a 38 % accent wash from the top left (CSS `linear-gradient(120deg, …, transparent 72%)`).
struct Tint: View {
    let colours: Palette.Importance

    var body: some View {
        colours.base.overlay(
            LinearGradient(stops: [.init(color: colours.accent.opacity(0.38), location: 0), .init(color: colours.accent.opacity(0), location: 0.72)],
                           startPoint: UnitPoint(x: -0.09, y: 0.16), endPoint: UnitPoint(x: 1.09, y: 0.84))
        )
    }
}

/// Inks on a tint, the same in both themes.
enum TintInk {
    static let title = Palette.titleInk
    /// The light theme's muted ink, since the tint stays light.
    static let muted = Color(uiColor: UIColor(Palette.mutedInk).resolvedColor(with: UITraitCollection(userInterfaceStyle: .light)))
    static let hairline = Palette.titleInk.opacity(0.2)
    static let soft = Color.white.opacity(0.7)
    static let onButton = Color.white
}

private struct TileBody: View {
    let tile: SmallTile
    let date: Date
    let notice: String?

    var body: some View {
        switch tile {
        case .running(let task, let openStart, let closedTotalMs, let othersRunning):
            RunningTile(task: task, openStart: openStart, totalMinutes: (closedTotalMs / 1000 + Int(date.timeIntervalSince(openStart))) / 60,
                        othersRunning: othersRunning, notice: notice)
        case .suggested(let task, let start, let daysLate, let position, let count):
            SuggestedTile(task: task, when: When(start: start, daysLate: daysLate, now: date), pager: Pager(position: position, count: count), notice: notice)
        case .nothingToSuggest:
            VStack(spacing: 6) {
                Text("Rien à proposer").font(HelpyFont.bold.size(15)).foregroundStyle(Palette.ink)
                if let notice { FailureText(text: notice) }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

/// `#petit-en-cours`: the session's timer ticks by itself; the total moves with each entry.
private struct RunningTile: View {
    let task: TileTask
    let openStart: Date
    let totalMinutes: Int
    let othersRunning: Int
    let notice: String?

    var body: some View {
        VStack(spacing: 0) {
            ObsidianButton(url: task.link) {
                Text(task.name)
                    .font(HelpyFont.bold.size(14)).foregroundStyle(TintInk.title)
                    .lineLimit(2).multilineTextAlignment(.center)
            }
            .padding(.horizontal, othersRunning > 0 ? 18 : 0)
            Spacer(minLength: 4)
            if let notice {
                FailureText(text: notice)
            } else {
                Text(timerInterval: openStart...Date.distantFuture, countsDown: false)
                    .font(HelpyFont.bold.size(36)).monospacedDigit().foregroundStyle(TintInk.title)
                    .multilineTextAlignment(.center).lineLimit(1).minimumScaleFactor(0.6)
            }
            Spacer(minLength: 4)
            HStack {
                RoundAction(intent: StopTaskIntent(path: task.path, taskName: task.name), label: "Arrêter le chrono", isFilled: false) {
                    RoundedRectangle(cornerRadius: 1.5).frame(width: 7, height: 7)
                }
                Spacer(minLength: 2)
                VStack(spacing: 1) {
                    Text(DurationText.of(minutes: totalMinutes)).font(HelpyFont.bold.size(11)).foregroundStyle(TintInk.title)
                    Text("en tout").font(HelpyFont.text.size(11)).foregroundStyle(TintInk.muted)
                }
                .monospacedDigit()
                Spacer(minLength: 2)
                RoundAction(intent: CompleteTaskIntent(path: task.path, taskName: task.name), label: "Terminer la tâche", isFilled: true) {
                    Image(systemName: "checkmark").font(.system(size: 11, weight: .bold))
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .overlay(alignment: .topTrailing) {
            if othersRunning > 0 {
                Text("+\(othersRunning)")
                    .font(HelpyFont.bold.size(11)).foregroundStyle(TintInk.title)
                    .padding(.horizontal, 5).frame(height: 16)
                    .background(TintInk.soft, in: Capsule())
                    .offset(x: 8, y: -8)
                    .accessibilityLabel("\(othersRunning) autre chrono en cours")
            }
        }
    }
}

/// `#petit-rien-en-cours`, `#petit-sans-heure`, `#petit-en-retard`.
private struct SuggestedTile: View {
    let task: TileTask
    let when: When
    let pager: Pager
    let notice: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ObsidianButton(url: task.link) {
                Text(task.name)
                    .font(HelpyFont.bold.size(15)).foregroundStyle(TintInk.title)
                    .lineLimit(2).multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let notice {
                FailureText(text: notice).padding(.vertical, 6)
            } else {
                when.padding(.top, 7)
                Spacer(minLength: 4)
            }
            Button(intent: StartTaskIntent(path: task.path, taskName: task.name)) {
                HStack(spacing: 6) {
                    Image(systemName: "play.fill").font(.system(size: 9))
                    Text("Démarrer").font(HelpyFont.bold.size(14))
                }
                .foregroundStyle(TintInk.onButton)
                .frame(maxWidth: .infinity).frame(height: 36)
                .background(TintInk.title, in: Capsule())
            }
            .buttonStyle(.plain)
            if pager.count > 1 {
                HStack {
                    Button(intent: NextSuggestionIntent()) {
                        HStack(spacing: 2) {
                            Text("Autre tâche").font(HelpyFont.text.size(11.5))
                            Image(systemName: "chevron.right").font(.system(size: 8, weight: .bold))
                        }
                        .foregroundStyle(TintInk.muted)
                        .frame(height: 18)
                    }
                    .buttonStyle(.plain)
                    Spacer(minLength: 4)
                    pager
                }
                .padding(.top, 2)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

/// When the suggestion is due: « dans 30 min » with its hour, « sans heure », or Helpy's
/// « En retard » pill.
private struct When: View {
    let start: Date?
    let daysLate: Int?
    let now: Date

    var body: some View {
        if let daysLate {
            OverduePill(text: "En retard · \(daysLate) j")
        } else if let start {
            let minutes = Int((start.timeIntervalSince(now) / 60).rounded(.up))
            HStack(alignment: .firstTextBaseline, spacing: 5) {
                Text(minutes >= 0 ? "dans" : "il y a").font(HelpyFont.text.size(12)).foregroundStyle(TintInk.muted)
                    .fixedSize()
                Text(DurationText.of(minutes: abs(minutes))).font(HelpyFont.bold.size(20)).foregroundStyle(TintInk.title)
                    .lineLimit(1).minimumScaleFactor(0.7)
                Spacer(minLength: 2)
                Text(HourText.of(start)).font(HelpyFont.text.size(12)).foregroundStyle(TintInk.muted)
                    .fixedSize()
            }
            .monospacedDigit()
        } else {
            Text("sans heure").font(HelpyFont.text.size(12)).foregroundStyle(TintInk.muted)
        }
    }
}

/// Helpy's `Pill size="sm" temperature="overdue"`, painted as its `pill-look` mixin paints it.
struct OverduePill: View {
    let text: String

    var body: some View {
        Text(text)
            .font(HelpyFont.text.size(12.5)).foregroundStyle(Palette.OverduePill.ink)
            .shadow(color: .black.opacity(0.15), radius: 1, y: 1)
            .padding(.horizontal, 8).frame(height: 20)
            .background(Self.gradient, in: Capsule())
    }

    /// The light stop moved `soften` toward the deep one, at `angle` degrees, ending at `endAt`.
    static var gradient: LinearGradient {
        let pill = Palette.OverduePill.self
        let radians = pill.angle * .pi / 180
        let (dx, dy) = (sin(radians) / 2, -cos(radians) / 2)
        let light = Color(uiColor: UIColor(pill.from).mixed(with: UIColor(pill.to), by: pill.soften))
        return LinearGradient(stops: [.init(color: light, location: 0), .init(color: pill.to, location: pill.endAt)],
                              startPoint: UnitPoint(x: 0.5 - dx, y: 0.5 - dy), endPoint: UnitPoint(x: 0.5 + dx, y: 0.5 + dy))
    }
}

/// Where the suggestion stands in Helpy's list: dots, or « 3 / 9 » when they would not fit.
private struct Pager: View {
    static let maxDots = 5
    let position: Int
    let count: Int

    var body: some View {
        if count > Self.maxDots {
            Text("\(position + 1) / \(count)").font(HelpyFont.text.size(11)).monospacedDigit().foregroundStyle(TintInk.muted)
        } else {
            HStack(spacing: 4) {
                ForEach(0..<count, id: \.self) { dot in
                    Circle().fill(dot == position ? TintInk.muted : TintInk.hairline).frame(width: 5, height: 5)
                }
            }
            .accessibilityHidden(true)
        }
    }
}

/// A 34 pt round button: soft for stop, filled ink for done.
private struct RoundAction<Intent: AppIntent, Icon: View>: View {
    let intent: Intent
    let label: String
    let isFilled: Bool
    @ViewBuilder let icon: () -> Icon

    var body: some View {
        Button(intent: intent) {
            icon()
                .foregroundStyle(isFilled ? TintInk.onButton : TintInk.title)
                .frame(width: 34, height: 34)
                .background(isFilled ? TintInk.title : TintInk.soft, in: Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

/// « 40 min », « 1 h 05 », « 2 h ».
enum DurationText {
    static func of(minutes: Int) -> String {
        let (hours, rest) = minutes.quotientAndRemainder(dividingBy: 60)
        if hours == 0 { return "\(rest) min" }
        return rest == 0 ? "\(hours) h" : "\(hours) h \(String(format: "%02d", rest))"
    }
}

/// « 16:30 ».
enum HourText {
    private static let formatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "fr_FR")
        formatter.dateFormat = "HH:mm"
        return formatter
    }()

    static func of(_ date: Date) -> String {
        formatter.string(from: date)
    }
}

extension SmallTile {
    /// The task the tile shows, nil when there is none.
    var task: TileTask? {
        switch self {
        case .running(let task, _, _, _), .suggested(let task, _, _, _, _): return task
        case .nothingToSuggest: return nil
        }
    }
}

extension UIColor {
    /// This colour moved `weight` of the way toward `other`, channel by channel in sRGB.
    func mixed(with other: UIColor, by weight: Double) -> UIColor {
        let (from, to) = (channels, other.channels)
        let blend = { (index: Int) in from[index] + (to[index] - from[index]) * weight }
        return UIColor(red: blend(0), green: blend(1), blue: blend(2), alpha: blend(3))
    }

    private var channels: [CGFloat] {
        var (red, green, blue, alpha): (CGFloat, CGFloat, CGFloat, CGFloat) = (0, 0, 0, 0)
        getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        return [red, green, blue, alpha]
    }
}
