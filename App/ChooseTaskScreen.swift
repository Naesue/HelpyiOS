import HelpyCore
import Observation
import SwiftUI
import UIKit
import WidgetKit

/// « Choisir une tâche », opened by the small tile's « Choisir » (`AppLink.chooseTask`). A tap
/// runs Helpy's `start`, or ■ in the band Helpy's `stop`, here in the app, then redraws the task
/// tiles. After a start the notice shows, and she is sent back to the home screen she came from.
/// Leaving the app closes the list, so the app opens on its own screen next time.
struct ChooseTaskScreen: View {
    let close: () -> Void
    @State private var model = ChooseTaskModel()
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        ScrollView {
            if let failure = model.failure {
                Text(failure).font(HelpyFont.text.size(14)).foregroundStyle(Palette.Choose.lateInk)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(20)
            }
            if let list = model.list {
                ChooseTaskView(list: list, busyPath: model.busyPath, start: { model.start($0) }, stop: { model.stop($0) }).padding(.bottom, 96)
            }
        }
        .background(Palette.paper.ignoresSafeArea())
        .overlay(alignment: .bottom) {
            if let name = model.startedName { StartedNotice(name: name).padding(12) }
        }
        .task { model.load() }
        .onChange(of: scenePhase) { if scenePhase == .background { close() } }
    }
}

@MainActor
@Observable
final class ChooseTaskModel {
    private(set) var list: ChooseTaskList?
    private(set) var failure: String?
    private(set) var busyPath: String?
    private(set) var startedName: String?

    /// Long enough to read the notice.
    private static let noticeSeconds = 1.5

    /// Reads the index and Helpy's five faces: quick enough for the main thread, except after
    /// midnight, when `TaskVault.day(on:)` has Helpy republish the day first.
    func load() {
        HelpyLog.app.log("choose: load the list")
        do {
            list = try ChooseTaskList.read()
            failure = nil
        } catch {
            show(error)
        }
    }

    func start(_ task: ChooseTask) {
        act("start", task) { try $0.start(task.path) } done: {
            self.startedName = task.name
            try? await Task.sleep(for: .seconds(Self.noticeSeconds))
            HomeScreen.goBack()
        }
    }

    func stop(_ task: ChooseTask) {
        act("stop", task) { try $0.stop(task.path) } done: { self.load() }
    }

    /// One tap: Helpy's action off the main thread, after any tile tap still running, then the task
    /// tiles redrawn, then `done`. A failure shows at the top of the list.
    private func act(_ action: String, _ task: ChooseTask, _ work: @escaping @Sendable (TaskVault) throws -> Void, done: @escaping () async -> Void) {
        guard busyPath == nil else { return }
        HelpyLog.taps.log("\(action, privacy: .public) « \(task.name, privacy: .public) » from the app")
        busyPath = task.path
        Task {
            do {
                try await Task.detached(priority: .userInitiated) { try SharedContainer.current().withTaskTap(work) }.value
                WidgetCenter.shared.reloadTimelines(ofKind: HelpyWidgetKind.tasks.rawValue)
                failure = nil
                busyPath = nil
                await done()
            } catch {
                busyPath = nil
                show(error)
            }
        }
    }

    private func show(_ error: Error) {
        let message = HelpyError.describe(error)
        HelpyLog.app.error("choose: \(message, privacy: .public)")
        failure = message
    }
}

/// Back to the home screen she tapped « Choisir » on. `suspend` is UIKit's private call for what
/// the home gesture does; this app is sideloaded, never reviewed, so it may use it.
private enum HomeScreen {
    static func goBack() {
        UIApplication.shared.perform(#selector(NSXPCConnection.suspend))
    }
}

extension ChooseTaskList {
    /// Her day as Helpy published it, with Helpy's faces from the vault.
    static func read() throws -> ChooseTaskList {
        try SharedContainer.current().withTaskVault { vault in
            let day = try vault.day(on: Date())
            let faces = try Palette.importance.indices.map { try vault.face(level: $0) }
            return try ChooseTaskList(day: day, faces: faces)
        }
    }

    init(day: HelpyDay, faces: [HelpyFace]) throws {
        let task = { (task: DayTask) in try ChooseTask(task, faces: faces) }
        self.init(dayTitle: try DayTitle.of(day.today), refreshedAt: day.refreshedAt,
                  band: try day.enCours.map { BandTask(task: try task($0.task), chrono: $0.chrono) },
                  lines: try ChooseLine.lines(of: day.next, task: task))
    }
}

extension ChooseTask {
    init(_ task: DayTask, faces: [HelpyFace]) throws {
        guard faces.indices.contains(task.importance) else {
            throw HelpyError.importanceOutsidePalette(name: task.name, level: task.importance)
        }
        self.init(path: task.path, name: task.name, level: task.importance, face: faces[task.importance])
    }
}

extension ChooseLine {
    /// `next` in Helpy's order, a section's start and a lateness block's badge put where they change.
    static func lines(of next: [NextTask], task: (DayTask) throws -> ChooseTask) throws -> [ChooseLine] {
        var lines: [ChooseLine] = []
        var previous: NextTask?
        for item in next {
            if let section = item.section, section != previous?.section { lines.append(.section(section)) }
            if let block = item.lateBlock, block != previous?.lateBlock { lines.append(.lateBlock(block)) }
            lines.append(.row(try task(item.task), pills: try item.pills.map(DrawnPill.init)))
            previous = item
        }
        return lines
    }
}

extension DrawnPill {
    /// A tier or a symbol the app cannot draw fails loud rather than drawing an empty pill.
    init(_ pill: RowPill) throws {
        guard UIImage(systemName: pill.icon) != nil else { throw HelpyError.symbolUnknown(pill.icon) }
        self.init(icon: pill.icon, label: pill.label, tone: try Palette.Pill.tone(named: pill.tier))
    }
}

/// « jeudi 3 décembre » from Helpy's `today`.
private enum DayTitle {
    static func of(_ today: String) throws -> String {
        let parser = DateFormatter()
        parser.locale = Locale(identifier: "en_US_POSIX")
        parser.dateFormat = "yyyy-MM-dd"
        guard let date = parser.date(from: today) else { throw HelpyError.indexDateUnreadable(field: "today", value: today) }
        let title = DateFormatter()
        title.locale = Locale(identifier: "fr_FR")
        title.dateFormat = "EEEE d MMMM"
        return title.string(from: date)
    }
}
