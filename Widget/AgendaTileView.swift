import AppIntents
import HelpyCore
import SwiftUI
import WidgetKit

/// The large tile of `maquette.html` (`#grand-agenda`): today's timeline beside « En retard »,
/// « Sans heure » and « Continuer », every card and row in the Carnet look on the paper, which
/// follows the theme.
struct AgendaTileView: View {
    let entry: AgendaEntry

    var body: some View {
        switch entry.state {
        case .failed(let message):
            FailureText(text: message)
        case .loaded(let tile):
            VStack(spacing: 0) {
                AgendaHeader(now: entry.date, refreshedAt: tile.refreshedAt)
                if !entry.notices.isEmpty {
                    FailureText(text: entry.notices.joined(separator: " · ")).frame(height: 28).padding(.top, 6)
                }
                HStack(alignment: .top, spacing: 12) {
                    AgendaTimeline(blocks: tile.blocks, now: entry.date, crossedOut: tile.crossedOut)
                    AgendaList(sections: [
                        AgendaSection(title: "En retard", ink: PaperInk.late, rows: tile.late),
                        AgendaSection(title: "Sans heure", ink: PaperInk.muted, rows: tile.noHour),
                        AgendaSection(title: "Continuer", ink: PaperInk.muted, rows: tile.continuing),
                    ], crossedOut: tile.crossedOut)
                }
                .padding(.top, 10)
            }
            .padding(16)
        }
    }
}

/// Inks on the paper. Helpy has no muted ink for its dark paper (its dark side is the theme's
/// `--text-muted`), so secondary text takes the plain ink there.
enum PaperInk {
    static let title = Color(light: Palette.titleInk, dark: Palette.ink)
    static let muted = Color(light: Palette.mutedInk, dark: Palette.ink)
    /// `$helpy-rose`, Helpy's overdue colour.
    static let late = Palette.nowLine
}

/// « jeudi 3 décembre », when Helpy last published her day, and « + » for a new task.
private struct AgendaHeader: View {
    let now: Date
    let refreshedAt: Date

    var body: some View {
        HStack(spacing: 8) {
            Text(Self.date.string(from: now)).font(HelpyFont.bold.size(15)).foregroundStyle(PaperInk.title).lineLimit(1)
            Spacer(minLength: 4)
            Text("à jour \(HourText.of(refreshedAt))").font(HelpyFont.text.size(12)).foregroundStyle(PaperInk.muted).fixedSize()
            Link(destination: ObsidianLink.newTask.widgetURL) {
                Image(systemName: "plus").font(.system(size: 11, weight: .bold)).foregroundStyle(PaperInk.title)
                    .frame(width: 26, height: 26)
                    .overlay(Circle().strokeBorder(PaperInk.title, lineWidth: 1.5))
            }
            .accessibilityLabel("Nouvelle tâche")
        }
        .frame(height: 26)
    }

    static let date: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "fr_FR")
        formatter.dateFormat = "EEEE d MMMM"
        return formatter
    }()
}

/// The hour before now and six more: hour labels in Fraunces, a hairline each hour, Helpy's blocks
/// where Helpy placed them, and the rose now line. A block that left fades out.
private struct AgendaTimeline: View {
    let blocks: [AgendaBlock]
    let now: Date
    let crossedOut: String?

    var body: some View {
        GeometryReader { space in
            let scale = TimelineScale(now: now, size: space.size)
            ZStack(alignment: .topLeading) {
                ForEach(scale.hours, id: \.self) { HourMark(hour: $0, scale: scale) }
                ForEach(blocks, id: \.item.path) { block in
                    let frame = scale.frame(of: block)
                    BlockCard(block: block, isPast: block.end <= scale.nowMinutes, isCrossedOut: block.item.path == crossedOut)
                        .frame(width: frame.width, height: frame.height)
                        .offset(x: frame.minX, y: frame.minY)
                        .transition(.opacity)
                }
                NowLine(width: scale.width - TimelineScale.gutter).offset(x: TimelineScale.gutter, y: scale.y(scale.nowMinutes) - NowLine.dot / 2)
            }
        }
        .clipped()
    }
}

/// Where a minute of today sits in the column. The window starts the hour before now, and stays
/// inside today.
struct TimelineScale {
    static let span = 6
    static let top: CGFloat = 6
    static let bottom: CGFloat = 8
    /// Left of the grid: the hour labels.
    static let gutter: CGFloat = 32
    /// Left of the blocks.
    static let blockInset: CGFloat = 38
    static let columnGap: CGFloat = 2

    let firstHour: Int
    let nowMinutes: Int
    let hourHeight: CGFloat
    let width: CGFloat

    init(now: Date, size: CGSize) {
        let clock = Calendar.current.dateComponents([.hour, .minute], from: now)
        nowMinutes = clock.hour! * 60 + clock.minute!
        firstHour = min(max(clock.hour! - 1, 0), 24 - Self.span)
        hourHeight = (size.height - Self.top - Self.bottom) / CGFloat(Self.span)
        width = size.width
    }

    var hours: [Int] { Array(firstHour...firstHour + Self.span) }

    func y(_ minutes: Int) -> CGFloat {
        Self.top + CGFloat(minutes - firstHour * 60) * hourHeight / 60
    }

    /// A block between its minutes, a point clear of the hour lines, in its column.
    func frame(of block: AgendaBlock) -> CGRect {
        let count = CGFloat(block.columnCount)
        let columnWidth = (width - Self.blockInset - Self.columnGap * (count - 1)) / count
        let top = y(block.start) + 1
        return CGRect(x: Self.blockInset + CGFloat(block.column) * (columnWidth + Self.columnGap), y: top,
                      width: columnWidth, height: y(block.end) - 1 - top)
    }
}

private struct HourMark: View {
    let hour: Int
    let scale: TimelineScale

    var body: some View {
        let y = scale.y(hour * 60)
        Text("\(hour % 24)h").font(HelpyFont.hour.size(11)).monospacedDigit().foregroundStyle(PaperInk.muted)
            .frame(width: 24, height: 12, alignment: .trailing)
            .offset(y: y - 6)
        Rectangle().fill(Palette.hairline)
            .frame(width: scale.width - TimelineScale.gutter, height: 1)
            .offset(x: TimelineScale.gutter, y: y)
    }
}

private struct NowLine: View {
    static let dot: CGFloat = 8
    let width: CGFloat

    var body: some View {
        ZStack(alignment: .leading) {
            Rectangle().fill(Palette.nowLine).frame(height: 1.5)
            Circle().fill(Palette.nowLine).frame(width: Self.dot, height: Self.dot).offset(x: -Self.dot / 2)
        }
        .frame(width: width, height: Self.dot)
    }
}

/// A timed task (ring and title) or event (title and start), faded once it has ended. A short
/// block shows the top of its title, cut by the card. An event shows its start only: Helpy
/// stretches a short block to 25 minutes, so its end would be wrong.
private struct BlockCard: View {
    let block: AgendaBlock
    let isPast: Bool
    let isCrossedOut: Bool

    var body: some View {
        HStack(alignment: .top, spacing: 6) {
            switch block.item {
            case .task(let task):
                RingButton(task: task, size: 15, isTicked: isCrossedOut).padding(.top, 1)
                Link(destination: task.link) {
                    Text(task.name).strikethrough(isCrossedOut, color: PaperInk.title).font(HelpyFont.bold.size(12.5)).foregroundStyle(PaperInk.title)
                        .lineLimit(2).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            case .event(_, let name, _):
                VStack(alignment: .leading, spacing: 0) {
                    Text(name).font(HelpyFont.bold.size(12.5)).foregroundStyle(PaperInk.title).lineLimit(1)
                    Text(String(format: "%02d:%02d", block.start / 60, block.start % 60))
                        .font(HelpyFont.hour.size(11)).monospacedDigit().foregroundStyle(PaperInk.muted)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(EdgeInsets(top: 3, leading: 9, bottom: 3, trailing: 6))
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .carnetCard(block.item.colour)
        .opacity(isPast ? 0.5 : 1)
    }
}

/// A captioned list of the column, in Helpy's order.
private struct AgendaSection {
    let title: String
    let ink: Color
    let rows: [AgendaRow]
}

/// « En retard », « Sans heure », then « Continuer », as Aujourd'hui orders them: as many rows as
/// the column holds, then « N de plus ». A row that left slides out to the right, and the rows
/// under it move up.
private struct AgendaList: View {
    let sections: [AgendaSection]
    let crossedOut: String?

    var body: some View {
        GeometryReader { space in
            let fold = ListFold(sections: sections.map { slots(of: $0.rows, in: space.size.width) }, height: space.size.height)
            let firstShown = fold.shown.firstIndex { $0 > 0 }
            VStack(alignment: .leading, spacing: 4) {
                ForEach(Array(sections.enumerated()), id: \.element.title) { index, section in
                    if fold.shown[index] > 0 {
                        Caption(text: section.title, ink: section.ink).padding(.top, index == firstShown ? 4 : 8)
                        rows(section.rows.prefix(fold.shown[index]))
                    }
                }
                if fold.hidden > 0 {
                    Text("\(fold.hidden) de plus").font(HelpyFont.text.size(11.5)).foregroundStyle(PaperInk.muted)
                        .padding(.leading, 28).padding(.top, 4)
                }
                if sections.allSatisfy({ $0.rows.isEmpty }) {
                    Text("Rien en retard, sans heure ni à continuer").font(HelpyFont.text.size(12)).foregroundStyle(PaperInk.muted).padding(.top, 4)
                }
            }
            .frame(width: space.size.width, alignment: .topLeading)
        }
    }

    private func rows(_ shown: ArraySlice<AgendaRow>) -> some View {
        ForEach(shown, id: \.item.path) { row in
            AgendaListRow(row: row, isCrossedOut: row.item.path == crossedOut)
                .transition(.move(edge: .trailing).combined(with: .opacity))
        }
    }

    private func slots(of rows: [AgendaRow], in width: CGFloat) -> [CGFloat] {
        rows.map { RowSlot.height(of: $0, columnWidth: width) }
    }
}

/// How many rows of each section the column holds, row by row, section by section, with room for
/// « N de plus » when some do not fit. Each row counts at its own slot (`RowSlot`), a section's
/// first row also pays its caption, and the fold stops at the first row that does not fit: a gap
/// at the bottom reads better than a row cut in half, and a later section never shows while an
/// earlier one hides rows.
struct ListFold {
    static let firstCaption: CGFloat = 25
    static let laterCaption: CGFloat = 29
    static let more: CGFloat = 22

    /// Rows shown of each section, in the sections' order.
    let shown: [Int]
    let hidden: Int

    init(sections: [[CGFloat]], height: CGFloat) {
        let total = sections.reduce(0) { $0 + $1.count }
        var shown = Self.fit(sections, room: height)
        if shown.reduce(0, +) < total {
            shown = Self.fit(sections, room: height - Self.more)
        }
        self.shown = shown
        hidden = total - shown.reduce(0, +)
    }

    private static func fit(_ sections: [[CGFloat]], room: CGFloat) -> [Int] {
        var room = room
        var shown = sections.map { _ in 0 }
        var caption = firstCaption
        for (index, slots) in sections.enumerated() where !slots.isEmpty {
            for slot in slots {
                let cost = shown[index] == 0 ? caption + slot : slot
                guard room >= cost else { return shown }
                room -= cost
                shown[index] += 1
            }
            caption = laterCaption
        }
        return shown
    }
}

/// The room a row takes in the column: its card plus the gap under it. A widget cannot measure a
/// SwiftUI row, but it can measure the title's text: the row is one line when that text fits the
/// width the ring, the days late and the triangle leave it, two (the title's line limit) otherwise.
/// The margin makes a borderline title count as two lines, so a row is never taller than its slot.
enum RowSlot {
    static let oneLine: CGFloat = 36
    static let twoLines: CGFloat = 44

    private static let cardPadding: CGFloat = 14
    private static let ring: CGFloat = 20
    private static let triangle: CGFloat = 22
    private static let gap: CGFloat = 6
    private static let margin: CGFloat = 4

    static func height(of row: AgendaRow, columnWidth: CGFloat) -> CGFloat {
        let room = columnWidth - cardPadding - widthBesideTitle(of: row)
        return textWidth(row.item.name, HelpyFont.text, 13.5) + margin <= room ? oneLine : twoLines
    }

    /// What shares the row with the title, and one gap for each of it.
    private static func widthBesideTitle(of row: AgendaRow) -> CGFloat {
        var beside: [CGFloat] = []
        if case .task = row.item { beside += [ring, triangle] }
        if let daysLate = row.daysLate { beside.append(textWidth("\(daysLate) j", HelpyFont.bold, 11)) }
        return beside.reduce(0, +) + gap * CGFloat(beside.count)
    }

    private static func textWidth(_ text: String, _ face: HelpyFont, _ points: CGFloat) -> CGFloat {
        guard let font = UIFont(name: face.rawValue, size: points) else {
            preconditionFailure("\(face.rawValue) is not registered in this process")
        }
        return (text as NSString).size(withAttributes: [.font: font]).width
    }
}

private struct Caption: View {
    let text: String
    let ink: Color

    var body: some View {
        Text(text.uppercased()).font(HelpyFont.bold.size(11)).tracking(0.55).foregroundStyle(ink)
            .frame(height: 16).padding(.bottom, 1)
    }
}

/// A Carnet row: ring, title, days late, triangle. An event row has only its title.
private struct AgendaListRow: View {
    let row: AgendaRow
    let isCrossedOut: Bool

    var body: some View {
        HStack(spacing: 6) {
            switch row.item {
            case .task(let task):
                RingButton(task: task, size: 20, isTicked: isCrossedOut)
                Link(destination: task.link) { title }
                lateness
                StartButton(task: task, isLive: !isCrossedOut)
            case .event:
                title
                lateness
            }
        }
        .padding(EdgeInsets(top: 3, leading: 10, bottom: 3, trailing: 4))
        .frame(minHeight: 32)
        .carnetCard(row.item.colour)
    }

    private var title: some View {
        Text(row.item.name).strikethrough(isCrossedOut, color: PaperInk.title).font(HelpyFont.text.size(13.5)).foregroundStyle(PaperInk.title)
            .lineLimit(2).multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder private var lateness: some View {
        if let daysLate = row.daysLate {
            Text("\(daysLate) j").font(HelpyFont.bold.size(11)).monospacedDigit().foregroundStyle(PaperInk.late).fixedSize()
        }
    }
}

/// The ring: the task is done. Ticked, it fills with a check while the row is crossed out, and
/// a second tap does nothing: Helpy already finished the task.
private struct RingButton: View {
    let task: TileTask
    let size: CGFloat
    let isTicked: Bool

    var body: some View {
        if isTicked {
            ring.accessibilityLabel("Terminée : \(task.name)")
        } else {
            Button(intent: CompleteTaskIntent(path: task.path, taskName: task.name)) { ring }
                .buttonStyle(.plain)
                .accessibilityLabel("Terminer : \(task.name)")
        }
    }

    private var ring: some View {
        ZStack {
            Circle().strokeBorder(task.colours.face, lineWidth: 2)
            if isTicked {
                Circle().fill(task.colours.face)
                Image(systemName: "checkmark").font(.system(size: size * 0.5, weight: .bold)).foregroundStyle(Palette.paper)
            }
        }
        .frame(width: size, height: size)
    }
}

/// The triangle: the task's chrono starts. A crossed-out row's does nothing.
private struct StartButton: View {
    let task: TileTask
    let isLive: Bool

    var body: some View {
        if isLive {
            Button(intent: StartTaskIntent(path: task.path, taskName: task.name)) { triangle }
                .buttonStyle(.plain)
                .accessibilityLabel("Démarrer : \(task.name)")
        } else {
            triangle
        }
    }

    private var triangle: some View {
        Image(systemName: "play.fill").font(.system(size: 7)).foregroundStyle(PaperInk.muted)
            .frame(width: 22, height: 22)
    }
}

extension View {
    /// Helpy's Carnet card: the colour at 9 % over the paper, a hairline, a 3 pt cap on the left.
    func carnetCard(_ colour: Color) -> some View {
        background(Palette.paper.overlay(colour.opacity(0.09)))
            .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(Palette.hairline, lineWidth: 1))
            .overlay(alignment: .leading) { colour.frame(width: 3) }
            .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
    }
}

extension Color {
    /// One of two colours by the theme it is drawn in.
    init(light: Color, dark: Color) {
        self.init(uiColor: UIColor { traits in UIColor(traits.userInterfaceStyle == .dark ? dark : light).resolvedColor(with: traits) })
    }
}
