import HelpyCore
import SwiftUI

/// « Choisir une tâche » as the approved page « Choisir · app » draws it: the « En cours » band,
/// then Helpy's `day.next` in Aujourd'hui's sections, lateness blocks and row pills. Compiled into
/// the snapshot target too, so it is drawn from what `ChooseTaskList` holds, never from the vault.
struct ChooseTaskList {
    /// « jeudi 3 décembre ».
    let dayTitle: String
    /// When Helpy last computed the day.
    let refreshedAt: Date
    let band: [BandTask]
    let lines: [ChooseLine]
}

/// A task as the screen draws it.
struct ChooseTask {
    let path: String
    let name: String
    /// Its importance, an index of `Palette.importance`.
    let level: Int
    /// Helpy's face for that level.
    let face: HelpyFace

    var colours: Palette.Importance { Palette.importance[level] }
}

/// A task of the « En cours » band, with what its pill shows.
struct BandTask {
    let task: ChooseTask
    let chrono: EnCoursChrono
}

/// A pill of a row, its tier already one the app paints.
struct DrawnPill {
    let icon: String
    let label: String
    let tone: Palette.Pill.Tone
}

/// A line of the list, in Helpy's order.
enum ChooseLine {
    /// Where a section starts; today's has no title, only its gap.
    case section(TodaySection)
    /// A lateness block's badge in « En retard ».
    case lateBlock(String)
    case row(ChooseTask, pills: [DrawnPill])
}

struct ChooseTaskView: View {
    let list: ChooseTaskList
    /// The task whose tap Helpy is running, drawn with a spinner.
    let busyPath: String?
    let start: (ChooseTask) -> Void
    let stop: (ChooseTask) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ChooseHeader(dayTitle: list.dayTitle, refreshedAt: list.refreshedAt)
            if !list.band.isEmpty {
                EnCoursBand(band: list.band, busyPath: busyPath, start: start, stop: stop).padding(.bottom, 16)
            }
            if list.lines.isEmpty {
                Text("Rien à proposer").font(HelpyFont.bold.size(15)).foregroundStyle(Palette.ink).padding(.leading, 8)
            }
            ForEach(Array(list.lines.enumerated()), id: \.offset) { _, line in
                ChooseLineView(line: line, busyPath: busyPath, start: start)
            }
        }
        .padding(.horizontal, 12)
    }
}

private struct ChooseHeader: View {
    let dayTitle: String
    let refreshedAt: Date

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text(dayTitle).font(HelpyFont.hour.size(16))
                Spacer()
                Text("à jour \(refreshedAt, format: .dateTime.hour().minute())").font(HelpyFont.text.size(12)).monospacedDigit()
            }
            .foregroundStyle(Palette.mutedInk)
            Text("Choisir une tâche").font(HelpyFont.hour.size(30)).foregroundStyle(Palette.ink).padding(.top, 4)
            Text("Un tap lance son chrono.").font(HelpyFont.text.size(14)).foregroundStyle(Palette.mutedInk).padding(.top, 6)
        }
        .padding(.horizontal, 8)
        .padding(.bottom, 16)
    }
}

private struct ChooseLineView: View {
    let line: ChooseLine
    let busyPath: String?
    let start: (ChooseTask) -> Void

    var body: some View {
        switch line {
        case .section(.late):
            SectionTitle(text: "En retard", ink: Palette.Choose.lateInk)
        case .section(.today):
            Color.clear.frame(height: 10)
        case .section(.continuing):
            SectionTitle(text: "Continuer", ink: Palette.mutedInk).padding(.top, 12)
        case .lateBlock(let label):
            LateBlockBadge(label: label)
        case .row(let task, let pills):
            ChooseRow(task: task, pills: pills, isBusy: busyPath == task.path) { start(task) }
        }
    }
}

/// Aujourd'hui's `.todo-list__section-label`.
private struct SectionTitle: View {
    let text: String
    let ink: Color

    var body: some View {
        Text(text.uppercased()).font(HelpyFont.bold.size(12.5)).tracking(0.6).foregroundStyle(ink)
            .padding(.leading, 4).padding(.bottom, 8)
    }
}

/// `.helpy-divider--rank`: the block's badge, then its rule.
private struct LateBlockBadge: View {
    let label: String

    var body: some View {
        HStack(spacing: 8) {
            Text(label.uppercased()).font(HelpyFont.text.size(12.5)).tracking(1).foregroundStyle(Palette.onDone)
                .padding(.horizontal, 5).frame(minWidth: 18, minHeight: 18)
                .background(Palette.Choose.rankBadge, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
            Rectangle().fill(Palette.Choose.rankRule).frame(height: 1)
        }
        .padding(.bottom, 8)
    }
}

/// A task row: its side tab, then its tinted card with Helpy's face, its title, its pills and ▶.
private struct ChooseRow: View {
    let task: ChooseTask
    let pills: [DrawnPill]
    let isBusy: Bool
    let start: () -> Void

    var body: some View {
        Button(action: start) {
            HStack(spacing: 12) {
                FaceMark(face: task.face, colour: task.colours.face)
                VStack(alignment: .leading, spacing: 4) {
                    Text(task.name).font(HelpyFont.text.size(15)).foregroundStyle(Palette.titleInk)
                        .lineLimit(2).multilineTextAlignment(.leading)
                    if !pills.isEmpty { PillRow(pills: pills).padding(.bottom, 4) }
                }
                Spacer(minLength: 0)
                ActionGlyph(systemName: "play.fill", isBusy: isBusy).opacity(0.6)
            }
            .padding(.vertical, 4).padding(.horizontal, 12)
            .frame(minHeight: 40)
            .background { RowTint(colours: task.colours).clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous)) }
            .padding(.leading, 24)
            .background(alignment: .leading) { SideTab(colour: task.colours.side) }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(isBusy)
        .padding(.bottom, 4)
        .accessibilityLabel("Démarrer le chrono : \(task.name)")
    }
}

private struct PillRow: View {
    let pills: [DrawnPill]

    var body: some View {
        HStack(spacing: 4) {
            ForEach(Array(pills.enumerated()), id: \.offset) { _, pill in
                TonePill(tone: pill.tone, height: 20) {
                    HStack(spacing: 4) {
                        Image(systemName: pill.icon).font(.system(size: 11))
                        Text(pill.label).font(HelpyFont.text.size(12.5)).monospacedDigit()
                    }
                }
            }
        }
    }
}

/// The « En cours » band: her `doing` tasks on the wash, each with its chrono's pill, ■ for one
/// that runs and ▶ for one paused or never started.
private struct EnCoursBand: View {
    let band: [BandTask]
    let busyPath: String?
    let start: (ChooseTask) -> Void
    let stop: (ChooseTask) -> Void

    var body: some View {
        VStack(spacing: 4) {
            ForEach(band, id: \.task.path) { entry in
                BandStrip(entry: entry, isBusy: busyPath == entry.task.path) {
                    if case .open = entry.chrono { stop(entry.task) } else { start(entry.task) }
                }
            }
        }
        .padding(4)
        .background(LinearGradient(colors: [Palette.Choose.bandPaint, Palette.Choose.bandPale], startPoint: .topLeading, endPoint: .bottomTrailing),
                    in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

private struct BandStrip: View {
    let entry: BandTask
    let isBusy: Bool
    let act: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            FaceMark(face: entry.task.face, colour: entry.task.colours.face)
            Text(entry.task.name).font(HelpyFont.text.size(15)).foregroundStyle(Palette.titleInk).lineLimit(1)
            Spacer(minLength: 0)
            LivePill(chrono: entry.chrono)
            Button(action: act) {
                ActionGlyph(systemName: isOpen ? "stop.fill" : "play.fill", isBusy: isBusy)
                    .background(Palette.onDone.opacity(0.6), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(entry.task.colours.accent.opacity(0.4), lineWidth: 1))
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(isBusy)
            .accessibilityLabel(isOpen ? "Arrêter le chrono : \(entry.task.name)" : "Démarrer le chrono : \(entry.task.name)")
        }
        .padding(.leading, 12).padding(.trailing, 2)
        .frame(minHeight: 36)
        .background { RowTint(colours: entry.task.colours).clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous)) }
        .padding(.leading, 24)
        .background(alignment: .leading) { SideTab(colour: entry.task.colours.side) }
    }

    private var isOpen: Bool {
        if case .open = entry.chrono { return true }
        return false
    }
}

/// The band's pill: an open chrono counts by itself; a paused one stands still at her worked time;
/// one never started reads the band's « — ».
private struct LivePill: View {
    let chrono: EnCoursChrono

    var body: some View {
        TonePill(tone: Palette.Pill.cool, height: 20) {
            HStack(spacing: 4) {
                Image(systemName: "hourglass").font(.system(size: 11)).opacity(0.7)
                clock.font(HelpyFont.text.size(12.5)).monospacedDigit()
            }
            .frame(minWidth: 66)
        }
    }

    @ViewBuilder private var clock: some View {
        switch chrono {
        case .open(let openStart, _):
            Text(timerInterval: openStart...Date.distantFuture, countsDown: false)
        case .paused(let workedMinutes):
            Text(timerInterval: Date().addingTimeInterval(-workedMinutes * 60)...Date.distantFuture, pauseTime: Date(), countsDown: false)
        case .notStarted:
            Text("—")
        }
    }
}

/// ▶ or ■ in a 24 pt box, a spinner while Helpy runs the tap.
private struct ActionGlyph: View {
    let systemName: String
    let isBusy: Bool

    var body: some View {
        Group {
            if isBusy { ProgressView().controlSize(.mini) } else { Image(systemName: systemName).font(.system(size: 11)) }
        }
        .foregroundStyle(Palette.titleInk)
        .frame(width: 24, height: 24)
    }
}

/// The base with the accent at 40 % fading out over 80 pt from the leading edge.
private struct RowTint: View {
    let colours: Palette.Importance

    var body: some View {
        colours.base.overlay(alignment: .leading) {
            LinearGradient(colors: [colours.accent.opacity(0.4), colours.accent.opacity(0)], startPoint: .leading, endPoint: .trailing).frame(width: 80)
        }
    }
}

/// The importance tab a row starts with, its ring at the centre of the part the card leaves out.
private struct SideTab: View {
    let colour: Color

    var body: some View {
        UnevenRoundedRectangle(topLeadingRadius: 8, bottomLeadingRadius: 8, style: .continuous)
            .fill(colour)
            .frame(width: 40, height: 30)
            .overlay(alignment: .leading) {
                Circle().fill(Palette.onDone.opacity(0.28))
                    .overlay(Circle().strokeBorder(Palette.onDone.opacity(0.75), lineWidth: 2))
                    .frame(width: 14, height: 14)
                    .padding(.leading, 7)
            }
    }
}

/// Helpy's face, drawn from its SVG's dots and strokes on the 24-point grid.
struct FaceMark: View {
    let face: HelpyFace
    let colour: Color

    var body: some View {
        Canvas { context, size in
            let scale = size.width / HelpyFace.grid
            for mark in face.marks {
                switch mark {
                case .dot(let x, let y, let radius):
                    context.fill(Path(ellipseIn: CGRect(x: (x - radius) * scale, y: (y - radius) * scale, width: 2 * radius * scale, height: 2 * radius * scale)),
                                 with: .color(colour))
                case .stroke(let segments, let width):
                    context.stroke(Self.path(segments, scale: scale), with: .color(colour),
                                   style: StrokeStyle(lineWidth: width * scale, lineCap: .round, lineJoin: .round))
                }
            }
        }
        .frame(width: 20, height: 20)
    }

    private static func path(_ segments: [HelpyFace.Segment], scale: Double) -> Path {
        var path = Path()
        for segment in segments {
            switch segment {
            case .move(let x, let y): path.move(to: CGPoint(x: x * scale, y: y * scale))
            case .line(let x, let y): path.addLine(to: CGPoint(x: x * scale, y: y * scale))
            case .quad(let controlX, let controlY, let x, let y):
                path.addQuadCurve(to: CGPoint(x: x * scale, y: y * scale), control: CGPoint(x: controlX * scale, y: controlY * scale))
            }
        }
        return path
    }
}

/// The notice after a tap: « Chrono lancé : … », over the list's foot.
struct StartedNotice: View {
    let name: String

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "play.fill").font(.system(size: 14)).frame(width: 34, height: 34)
                .background(Palette.done, in: Circle())
            VStack(alignment: .leading, spacing: 2) {
                Text("Chrono lancé : \(name)").font(HelpyFont.bold.size(15)).lineLimit(2)
                Text("Les widgets se mettent à jour.").font(HelpyFont.text.size(13)).opacity(0.78)
            }
            Spacer(minLength: 0)
        }
        .foregroundStyle(Palette.onDone)
        .padding(.vertical, 12).padding(.horizontal, 14)
        .background(Palette.titleInk, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .shadow(color: .black.opacity(0.28), radius: 14, y: 10)
    }
}
