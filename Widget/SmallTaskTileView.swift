import AppIntents
import HelpyCore
import SwiftUI
import WidgetKit

/// The small task tile of `maquette.html` (`#petit-en-cours`, `#petit-rien-en-cours`,
/// `#petit-sans-heure`, `#petit-en-retard`): tinted by the task's importance, which stays light in
/// dark mode as Helpy's task rows do, so its inks do not follow the theme. While she picks, it is
/// the paper with a tinted row per task.
struct SmallTaskTileView: View {
    let entry: TaskTileEntry

    var body: some View {
        switch entry.state {
        case .failed(let message):
            FailureText(text: message)
        case .loaded(let tile):
            TileBody(tile: tile, date: entry.date, notice: entry.notices.isEmpty ? nil : entry.notices.joined(separator: " · "))
                .padding(tile.margin)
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
    static let soft = Color.white.opacity(0.7)
    static let onButton = Color.white
}

private struct TileBody: View {
    let tile: SmallTile
    let date: Date
    let notice: String?

    var body: some View {
        switch tile {
        case .enCours(let task, let chrono, let othersDoing):
            EnCoursTile(task: task, chrono: chrono, date: date, othersDoing: othersDoing, notice: notice)
        case .suggested(let task, let start, let daysLate):
            SuggestedTile(task: task, when: When(start: start, daysLate: daysLate, now: date), notice: notice)
        case .picking(let page):
            PickerTile(page: page)
        case .nothingToSuggest:
            VStack(spacing: 6) {
                Text("Rien à proposer").font(HelpyFont.bold.size(15)).foregroundStyle(Palette.ink)
                if let notice { FailureText(text: notice) }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

/// `#petit-en-cours`: the « en cours » band's first task. An open chrono's timer ticks by itself
/// and its total moves with each entry, with ■ to stop it; one paused or never started stands
/// still as the band's pill does, with ▶ to start it.
private struct EnCoursTile: View {
    let task: TileTask
    let chrono: EnCoursChrono
    let date: Date
    let othersDoing: Int
    let notice: String?

    var body: some View {
        VStack(spacing: 0) {
            ObsidianButton(url: task.link) {
                Text(task.name)
                    .font(HelpyFont.bold.size(14)).foregroundStyle(TintInk.title)
                    .lineLimit(2).multilineTextAlignment(.center)
            }
            .padding(.horizontal, othersDoing > 0 ? 18 : 0)
            Spacer(minLength: 4)
            if let notice { FailureText(text: notice) } else { ChronoClock(chrono: chrono, date: date) }
            Spacer(minLength: 4)
            HStack {
                ChronoAction(task: task, chrono: chrono)
                Spacer(minLength: 2)
                if case .open(let openStart, let closedTotalMs) = chrono {
                    ChronoTotal(minutes: (closedTotalMs / 1000 + Int(date.timeIntervalSince(openStart))) / 60)
                }
                Spacer(minLength: 2)
                DoneToggle(task: task, size: 34) { InkCheck() }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .overlay(alignment: .topTrailing) {
            if othersDoing > 0 {
                Text("+\(othersDoing)")
                    .font(HelpyFont.bold.size(11)).foregroundStyle(TintInk.title)
                    .padding(.horizontal, 5).frame(height: 16)
                    .background(TintInk.soft, in: Capsule())
                    .offset(x: 8, y: -8)
                    .accessibilityLabel("\(othersDoing) autre(s) tâche(s) en cours")
            }
        }
    }
}

/// The tile's done circle unticked: a check in the tint's ink, as in `#petit-en-cours`.
struct InkCheck: View {
    var body: some View {
        Circle().fill(TintInk.title)
            .overlay(Image(systemName: "checkmark").font(.system(size: 11, weight: .bold)).foregroundStyle(TintInk.onButton))
    }
}

/// The band's pill at the tile's size: an open chrono counts by itself; a paused one stands still
/// at her worked time beside the band's pause sign; one never started reads the band's « — ».
private struct ChronoClock: View {
    let chrono: EnCoursChrono
    let date: Date

    var body: some View {
        Group {
            switch chrono {
            case .open(let openStart, _):
                Text(timerInterval: openStart...Date.distantFuture, countsDown: false)
            case .paused(let workedMinutes):
                HStack(spacing: 6) {
                    Image(systemName: "pause.fill").font(.system(size: 18, weight: .bold))
                    Text(timerInterval: date.addingTimeInterval(-workedMinutes * 60)...Date.distantFuture, pauseTime: date, countsDown: false)
                }
            case .notStarted:
                Text("—")
            }
        }
        .font(HelpyFont.bold.size(36)).monospacedDigit().foregroundStyle(TintInk.title)
        .multilineTextAlignment(.center).lineLimit(1).minimumScaleFactor(0.6)
    }
}

/// ■ stops an open chrono; ▶ starts one paused or never started (Helpy's `start`).
private struct ChronoAction: View {
    let task: TileTask
    let chrono: EnCoursChrono

    var body: some View {
        if case .open = chrono {
            RoundAction(intent: StopTaskIntent(path: task.path, taskName: task.name), label: "Arrêter le chrono") {
                RoundedRectangle(cornerRadius: 1.5).frame(width: 7, height: 7)
            }
        } else {
            RoundAction(intent: StartTaskIntent(path: task.path, taskName: task.name), label: "Démarrer le chrono") {
                Image(systemName: "play.fill").font(.system(size: 10))
            }
        }
    }
}

/// « 1 h 40 en tout »: the closed sessions and the open one.
private struct ChronoTotal: View {
    let minutes: Int

    var body: some View {
        VStack(spacing: 1) {
            Text(DurationText.of(minutes: minutes)).font(HelpyFont.bold.size(11)).foregroundStyle(TintInk.title)
            Text("en tout").font(HelpyFont.text.size(11)).foregroundStyle(TintInk.muted)
        }
        .monospacedDigit()
    }
}

/// `#petit-rien-en-cours`, `#petit-sans-heure`, `#petit-en-retard`, with « Choisir » in place of
/// « Autre tâche ».
private struct SuggestedTile: View {
    let task: TileTask
    let when: When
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
            ChooseButton()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

/// « Choisir »: the tile lists Helpy's tasks to pick from. It is the tile's width and 44 pt tall,
/// its lower half over the tile's bottom margin, so its label sits where « Autre tâche » did.
private struct ChooseButton: View {
    var body: some View {
        Button(intent: OpenPickerIntent()) {
            HStack(spacing: 4) {
                Text("Choisir").font(HelpyFont.bold.size(13))
                Image(systemName: "chevron.down").font(.system(size: 9, weight: .bold))
            }
            .foregroundStyle(TintInk.title)
            .frame(maxWidth: .infinity, minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.bottom, -16)
    }
}

/// The list « Choisir » opens: a page of `day.next` in Helpy's order, a tinted row per task, then
/// ▼ for the next page and ✕ to go back. A title becomes the tile's task. The list shows no
/// banner: the tile she comes back to shows it.
private struct PickerTile: View {
    let page: PickerPage

    var body: some View {
        VStack(spacing: 6) {
            ForEach(page.tasks, id: \.path) { PickerRow(task: $0) }
            Spacer(minLength: 0)
            HStack(spacing: 6) {
                if page.pageCount > 1 {
                    Button(intent: NextPickerPageIntent()) {
                        HStack(spacing: 6) {
                            Image(systemName: "chevron.down").font(.system(size: 12, weight: .bold))
                            Text("\(page.page + 1) / \(page.pageCount)").font(HelpyFont.text.size(12)).monospacedDigit()
                        }
                        .outlinedControl(Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Tâches suivantes")
                } else {
                    Spacer(minLength: 0)
                }
                Button(intent: ClosePickerIntent()) {
                    Image(systemName: "xmark").font(.system(size: 12, weight: .bold)).outlinedControl(Circle()).frame(width: 44)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Fermer la liste")
            }
        }
    }
}

/// A task of the list: its title on its tint, one line.
private struct PickerRow: View {
    let task: TileTask

    var body: some View {
        Button(intent: PickTaskIntent(path: task.path)) {
            Text(task.name)
                .font(HelpyFont.bold.size(14)).foregroundStyle(TintInk.title)
                .lineLimit(1).truncationMode(.tail)
                .padding(.horizontal, 12)
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .background(Tint(colours: task.colours))
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Choisir : \(task.name)")
    }
}

private extension View {
    /// The Carnet outline of the agenda's « + », 34 pt tall, in a 44 pt touch area.
    func outlinedControl<Outline: InsettableShape>(_ outline: Outline) -> some View {
        foregroundStyle(PaperInk.title)
            .frame(maxWidth: .infinity).frame(height: 34)
            .overlay(outline.strokeBorder(PaperInk.title, lineWidth: 1.5))
            .frame(height: 44)
            .contentShape(Rectangle())
    }
}

/// When the suggestion is due: « dans 30 min » with its hour, « dans la journée », or Helpy's
/// « En retard » pill.
private struct When: View {
    let start: Date?
    let daysLate: Int?
    let now: Date

    var body: some View {
        if let daysLate {
            TonePill(tone: Palette.Pill.overdue, height: 20) { Text("En retard · \(daysLate) j").font(HelpyFont.text.size(12.5)) }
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
            Text("dans la journée").font(HelpyFont.text.size(12)).foregroundStyle(TintInk.muted)
        }
    }
}

/// Helpy's `Pill` in a `$pill-variants` tier (`DatePill`'s « En retard », « Continuer »'s DURING
/// pill), painted as its `pill-look` mixin paints it, white ink with its shadow.
struct TonePill<Content: View>: View {
    let tone: Palette.Pill.Tone
    let height: CGFloat
    @ViewBuilder let content: () -> Content

    var body: some View {
        content()
            .foregroundStyle(Palette.Pill.ink)
            .shadow(color: .black.opacity(0.15), radius: 1, y: 1)
            .padding(.horizontal, height * 0.4).frame(height: height)
            .background(gradient, in: Capsule())
    }

    /// The light stop moved `soften` toward the deep one, at `angle` degrees, ending at `endAt`.
    private var gradient: LinearGradient {
        let radians = Palette.Pill.angle * .pi / 180
        let (dx, dy) = (sin(radians) / 2, -cos(radians) / 2)
        let light = Color(uiColor: UIColor(tone.from).mixed(with: UIColor(tone.to), by: Palette.Pill.soften))
        return LinearGradient(stops: [.init(color: light, location: 0), .init(color: tone.to, location: Palette.Pill.endAt)],
                              startPoint: UnitPoint(x: 0.5 - dx, y: 0.5 - dy), endPoint: UnitPoint(x: 0.5 + dx, y: 0.5 + dy))
    }
}

/// A 34 pt soft round button: ■ or ▶.
private struct RoundAction<Intent: AppIntent, Icon: View>: View {
    let intent: Intent
    let label: String
    @ViewBuilder let icon: () -> Icon

    var body: some View {
        Button(intent: intent) {
            icon()
                .foregroundStyle(TintInk.title)
                .frame(width: 34, height: 34)
                .background(TintInk.soft, in: Circle())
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
        case .enCours(let task, _, _), .suggested(let task, _, _): return task
        case .picking, .nothingToSuggest: return nil
        }
    }

    /// The tile's margin: the list's 44 pt rows take a little of it.
    var margin: CGFloat {
        if case .picking = self { return 12 }
        return 16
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
