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
/// still as the band's pill does, with ▶ to start it. The clock, ■ or ▶ and the total are one
/// toggle (`ChronoToggle`), so a tap on any of them flips them all at once.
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
            ChronoToggle(task: task, isRunning: chrono.isOpen) { isRunning in
                EnCoursChronoFace(chrono: chrono, isRunning: isRunning, date: date, notice: notice)
            }
            .overlay(alignment: .bottomTrailing) { DoneToggle(task: task, size: 34) { InkCheck() } }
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

/// The en-cours tile's chrono as the toggle shows it: the clock, ■ or ▶, and the total, with
/// room on the right for the done circle laid over it. `isRunning` is the toggle's state, which
/// the system flips the moment she taps, so the clock stops (or loses its pause sign) before
/// Helpy has run; the reload then draws what Helpy published.
struct EnCoursChronoFace: View {
    let chrono: EnCoursChrono
    let isRunning: Bool
    let date: Date
    let notice: String?

    var body: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 4)
            if let notice { FailureText(text: notice) } else { ChronoClock(chrono: chrono, isRunning: isRunning, date: date) }
            Spacer(minLength: 4)
            HStack {
                ChronoGlyph(isRunning: isRunning, size: 10)
                    .foregroundStyle(TintInk.title)
                    .frame(width: 34, height: 34)
                    .background(TintInk.soft, in: Circle())
                Spacer(minLength: 2)
                if case .open(let openStart, let closedTotalMs) = chrono {
                    ChronoTotal(minutes: (closedTotalMs / 1000 + Int(date.timeIntervalSince(openStart))) / 60)
                }
                Spacer(minLength: 2)
                Color.clear.frame(width: 34, height: 34)
            }
        }
    }
}

extension EnCoursChrono {
    var isOpen: Bool {
        if case .open = self { return true }
        return false
    }
}

/// The band's pill at the tile's size: an open chrono counts by itself; a paused one stands still
/// at her worked time beside the band's pause sign; one never started reads the band's « — ».
/// Tapped, before Helpy answers: a stopped chrono shows the pause sign alone, since the instant
/// Helpy stops it is not known yet, and a started one stands still without it.
private struct ChronoClock: View {
    let chrono: EnCoursChrono
    let isRunning: Bool
    let date: Date

    var body: some View {
        Group {
            switch chrono {
            case .open(let openStart, _):
                if isRunning { Text(timerInterval: openStart...Date.distantFuture, countsDown: false) } else { PauseSign() }
            case .paused(let workedMinutes):
                HStack(spacing: 6) {
                    if !isRunning { PauseSign() }
                    Text(timerInterval: date.addingTimeInterval(-workedMinutes * 60)...Date.distantFuture, pauseTime: date, countsDown: false)
                }
            case .notStarted:
                if isRunning { Text(timerInterval: date...date, pauseTime: date, countsDown: false) } else { Text("—") }
            }
        }
        .font(HelpyFont.bold.size(36)).monospacedDigit().foregroundStyle(TintInk.title)
        .multilineTextAlignment(.center).lineLimit(1).minimumScaleFactor(0.6)
    }
}

private struct PauseSign: View {
    var body: some View {
        Image(systemName: "pause.fill").font(.system(size: 18, weight: .bold))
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
            ChronoToggle(task: task, isRunning: false) { isRunning in
                HStack(spacing: 6) {
                    ChronoGlyph(isRunning: isRunning, size: 9)
                    Text(isRunning ? "En cours" : "Démarrer").font(HelpyFont.bold.size(14))
                }
                .foregroundStyle(TintInk.onButton)
                .frame(maxWidth: .infinity).frame(height: 36)
                .background(TintInk.title, in: Capsule())
            }
            ChooseButton()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

/// « Choisir »: the Helpy app's list of Helpy's tasks (`AppLink.chooseTask`), where a tap starts
/// one. It is the tile's width and 44 pt tall, its lower half over the tile's bottom margin, so its
/// label sits where « Autre tâche » did.
private struct ChooseButton: View {
    var body: some View {
        Link(destination: AppLink.chooseTask) {
            HStack(spacing: 4) {
                Text("Choisir").font(HelpyFont.bold.size(13))
                Image(systemName: "chevron.right").font(.system(size: 9, weight: .bold))
            }
            .foregroundStyle(TintInk.title)
            .frame(maxWidth: .infinity, minHeight: 44)
            .contentShape(Rectangle())
        }
        .padding(.bottom, -16)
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
        case .nothingToSuggest: return nil
        }
    }
}
