import AppIntents
import HelpyCore
import SwiftUI
import WidgetKit

/// The large tile of `maquette.html` (`#grand-agenda`): today's timeline beside « En retard » and
/// « Sans heure », every card and row in the Carnet look on the paper, which follows the theme.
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
                    AgendaTimeline(blocks: tile.blocks, window: TimelineWindow(now: entry.date))
                    AgendaList(late: tile.late, noHour: tile.noHour)
                }
                .padding(.top, 10)
            }
            .padding(16)
        }
    }
}

/// Inks on the paper, which follows the theme.
enum PaperInk {
    static let title = Color(light: Palette.titleInk, dark: Palette.ink)
    static let muted = Palette.mutedInk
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
            ObsidianButton(url: ObsidianLink.newTask.url) {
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

/// The timeline, then a card for her timed tasks that start after it.
private struct AgendaTimeline: View {
    let blocks: [AgendaBlock]
    let window: TimelineWindow

    var body: some View {
        VStack(spacing: 6) {
            TimelineGrid(blocks: blocks, window: window)
            if let later = LaterTasks(blocks: blocks, after: window) { LaterTasksCard(later: later) }
        }
    }
}

/// Hour labels in Fraunces, a hairline each whole hour, Helpy's blocks where Helpy placed them,
/// and the rose now line.
private struct TimelineGrid: View {
    let blocks: [AgendaBlock]
    let window: TimelineWindow

    var body: some View {
        GeometryReader { space in
            let scale = TimelineScale(window: window, size: space.size)
            ZStack(alignment: .topLeading) {
                ForEach(window.hours, id: \.self) { HourMark(hour: $0, scale: scale) }
                ForEach(blocks.indices, id: \.self) { index in
                    let frame = scale.frame(of: blocks[index])
                    BlockCard(block: blocks[index], isPast: blocks[index].end <= window.nowMinutes)
                        .frame(width: frame.width, height: frame.height)
                        .offset(x: frame.minX, y: frame.minY)
                }
                NowLine(width: scale.width - TimelineScale.gutter).offset(x: TimelineScale.gutter, y: scale.y(window.nowMinutes) - NowLine.dot / 2)
            }
        }
        .clipped()
    }
}

/// The minutes the timeline shows: from an hour before now (midnight at the earliest), `span`
/// hours on. Past midnight the hours are tomorrow's and stay empty.
struct TimelineWindow {
    static let span = 6

    let nowMinutes: Int
    let firstMinute: Int

    init(now: Date) {
        let clock = Calendar.current.dateComponents([.hour, .minute], from: now)
        nowMinutes = clock.hour! * 60 + clock.minute!
        firstMinute = max(nowMinutes - 60, 0)
    }

    var endMinute: Int { firstMinute + Self.span * 60 }

    /// The whole hours inside the window, where the grid draws its lines.
    var hours: [Int] { Array(((firstMinute + 59) / 60)...(endMinute / 60)) }
}

/// « +1 tâche à 16h30 », « +3 tâches dès 16h30 »: her timed tasks of today that start after the
/// window, with the colour of the first of them.
struct LaterTasks {
    let count: Int
    let firstStart: Int
    let colour: Color

    /// Nil when none starts after the window.
    init?(blocks: [AgendaBlock], after window: TimelineWindow) {
        let later = blocks.filter { $0.item.isTask && $0.labelStart >= window.endMinute }
        guard let first = later.min(by: { $0.labelStart < $1.labelStart }) else { return nil }
        count = later.count
        firstStart = first.labelStart
        colour = first.item.colour
    }

    var text: String {
        count == 1 ? "+1 tâche à \(HourLabel.of(firstStart))" : "+\(count) tâches dès \(HourLabel.of(firstStart))"
    }
}

/// « 16h », « 16h30 », as the timeline's hour labels write them.
enum HourLabel {
    static func of(_ minutes: Int) -> String {
        let (hour, minute) = minutes.quotientAndRemainder(dividingBy: 60)
        return minute == 0 ? "\(hour % 24)h" : "\(hour % 24)h\(String(format: "%02d", minute))"
    }
}

/// Where a minute of today sits in the column.
struct TimelineScale {
    static let top: CGFloat = 6
    static let bottom: CGFloat = 8
    /// Left of the grid: the hour labels.
    static let gutter: CGFloat = 32
    /// Left of the blocks.
    static let blockInset: CGFloat = 38
    static let columnGap: CGFloat = 2

    let window: TimelineWindow
    let hourHeight: CGFloat
    let width: CGFloat

    init(window: TimelineWindow, size: CGSize) {
        self.window = window
        hourHeight = (size.height - Self.top - Self.bottom) / CGFloat(TimelineWindow.span)
        width = size.width
    }

    func y(_ minutes: Int) -> CGFloat {
        Self.top + CGFloat(minutes - window.firstMinute) * hourHeight / 60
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
        Text(HourLabel.of(hour * 60)).font(HelpyFont.hour.size(11)).monospacedDigit().foregroundStyle(PaperInk.muted)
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

/// A timed task (ring and title) or event (title and hours), faded once it has ended. A short
/// block shows the top of its title, cut by the card. An event's hours are the ones it really
/// spans, never its block, which Helpy stretches to 25 minutes.
private struct BlockCard: View {
    let block: AgendaBlock
    let isPast: Bool

    var body: some View {
        HStack(alignment: .top, spacing: 6) {
            switch block.item {
            case .task(let task):
                RingButton(task: task, size: 15).padding(.top, 1)
                ObsidianButton(url: task.link) {
                    Text(task.name).font(HelpyFont.bold.size(12.5)).foregroundStyle(PaperInk.title)
                        .lineLimit(2).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            case .event(let name, _):
                VStack(alignment: .leading, spacing: 0) {
                    Text(name).font(HelpyFont.bold.size(12.5)).foregroundStyle(PaperInk.title).lineLimit(1)
                    Text(block.rangeText)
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

/// « +3 tâches dès 21h30 », a pale Carnet row under the timeline, in line with its blocks.
private struct LaterTasksCard: View {
    let later: LaterTasks

    var body: some View {
        Text(later.text).font(HelpyFont.text.size(12)).foregroundStyle(PaperInk.muted).lineLimit(1).minimumScaleFactor(0.8)
            .padding(EdgeInsets(top: 4, leading: 10, bottom: 4, trailing: 6))
            .frame(maxWidth: .infinity, minHeight: 26, alignment: .leading)
            .carnetCard(later.colour)
            .padding(.leading, TimelineScale.blockInset)
    }
}

/// « En retard », then « Sans heure », as many rows as the column holds, then « N de plus ».
private struct AgendaList: View {
    let late: [AgendaRow]
    let noHour: [AgendaRow]

    var body: some View {
        GeometryReader { space in
            let fold = ListFold(late: late.count, noHour: noHour.count, height: space.size.height)
            VStack(alignment: .leading, spacing: 4) {
                if fold.late > 0 {
                    Caption(text: "En retard", ink: PaperInk.late).padding(.top, 4)
                    ForEach(0..<fold.late, id: \.self) { AgendaListRow(row: late[$0]) }
                }
                if fold.noHour > 0 {
                    Caption(text: "Sans heure", ink: PaperInk.muted).padding(.top, fold.late > 0 ? 8 : 4)
                    ForEach(0..<fold.noHour, id: \.self) { AgendaListRow(row: noHour[$0]) }
                }
                if fold.hidden > 0 {
                    Text("\(fold.hidden) de plus").font(HelpyFont.text.size(11.5)).foregroundStyle(PaperInk.muted)
                        .padding(.leading, 28).padding(.top, 4)
                }
                if late.isEmpty && noHour.isEmpty {
                    Text("Rien en retard ni sans heure").font(HelpyFont.text.size(12)).foregroundStyle(PaperInk.muted).padding(.top, 4)
                }
            }
            .frame(width: space.size.width, alignment: .topLeading)
        }
    }
}

/// How many rows of each list the column holds, « En retard » first, with room for « N de plus »
/// when some do not fit. A widget cannot measure its rows, so each counts at its tallest (a
/// two-line title): a gap at the bottom reads better than a row cut in half.
struct ListFold {
    static let row: CGFloat = 44
    static let firstCaption: CGFloat = 25
    static let secondCaption: CGFloat = 29
    static let more: CGFloat = 22

    let late: Int
    let noHour: Int
    let hidden: Int

    init(late: Int, noHour: Int, height: CGFloat) {
        var shown = Self.fit(late: late, noHour: noHour, room: height)
        if shown.late + shown.noHour < late + noHour {
            shown = Self.fit(late: late, noHour: noHour, room: height - Self.more)
        }
        self.late = shown.late
        self.noHour = shown.noHour
        hidden = late + noHour - shown.late - shown.noHour
    }

    private static func fit(late: Int, noHour: Int, room: CGFloat) -> (late: Int, noHour: Int) {
        var room = room
        let shownLate = take(late, caption: firstCaption, room: &room)
        return (shownLate, take(noHour, caption: shownLate > 0 ? secondCaption : firstCaption, room: &room))
    }

    private static func take(_ count: Int, caption: CGFloat, room: inout CGFloat) -> Int {
        guard count > 0, room >= caption + row else { return 0 }
        let shown = min(count, Int((room - caption) / row))
        room -= caption + CGFloat(shown) * row
        return shown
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

    var body: some View {
        HStack(spacing: 6) {
            switch row.item {
            case .task(let task):
                RingButton(task: task, size: 20)
                ObsidianButton(url: task.link) { title }
                lateness
                StartButton(task: task)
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
        Text(row.item.name).font(HelpyFont.text.size(13.5)).foregroundStyle(PaperInk.title)
            .lineLimit(2).multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder private var lateness: some View {
        if let daysLate = row.daysLate {
            Text("\(daysLate) j").font(HelpyFont.bold.size(11)).monospacedDigit().foregroundStyle(PaperInk.late).fixedSize()
        }
    }
}

/// The ring: the task is done.
private struct RingButton: View {
    let task: TileTask
    let size: CGFloat

    var body: some View {
        Button(intent: CompleteTaskIntent(path: task.path, taskName: task.name)) {
            Circle().strokeBorder(task.colours.face, lineWidth: 2).frame(width: size, height: size)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Terminer : \(task.name)")
    }
}

/// The triangle: the task's chrono starts.
private struct StartButton: View {
    let task: TileTask

    var body: some View {
        Button(intent: StartTaskIntent(path: task.path, taskName: task.name)) {
            Image(systemName: "play.fill").font(.system(size: 7)).foregroundStyle(PaperInk.muted)
                .frame(width: 22, height: 22)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Démarrer : \(task.name)")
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
