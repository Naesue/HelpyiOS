import AppIntents
import HelpyCore
import SwiftUI
import WidgetKit

/// ▶ and ■ as one toggle, on while her chrono runs: ▶ runs Helpy's `start`, ■ its `stop`. The
/// system flips a toggle the moment she touches it, its optimistic state, so ■ shows at once on a
/// ▶ (and ▶ on a ■), before Helpy's action has run; the reload then draws what Helpy published.
struct ChronoToggle<Face: View>: View {
    let task: TileTask
    let isRunning: Bool
    @ViewBuilder let face: (Bool) -> Face

    var body: some View {
        toggle
            .toggleStyle(ChronoToggleStyle(face: face))
            .accessibilityLabel(isRunning ? "Arrêter le chrono : \(task.name)" : "Démarrer : \(task.name)")
    }

    @ViewBuilder private var toggle: some View {
        if isRunning {
            Toggle(isOn: true, intent: StopTaskIntent(path: task.path, taskName: task.name)) { Text("Arrêter le chrono") }
        } else {
            Toggle(isOn: false, intent: StartTaskIntent(path: task.path, taskName: task.name)) { Text("Démarrer le chrono") }
        }
    }
}

struct ChronoToggleStyle<Face: View>: ToggleStyle {
    let face: (Bool) -> Face

    func makeBody(configuration: Configuration) -> some View {
        face(configuration.isOn)
            .animation(.timingCurve(0.25, 0.1, 0.25, 1, duration: 0.15), value: configuration.isOn)
    }
}

/// ■ while the chrono runs, ▶ otherwise, `size` points tall.
struct ChronoGlyph: View {
    let isRunning: Bool
    let size: CGFloat

    var body: some View {
        if isRunning {
            RoundedRectangle(cornerRadius: size * 0.2).frame(width: size * 0.7, height: size * 0.7)
        } else {
            Image(systemName: "play.fill").font(.system(size: size))
        }
    }
}

/// Obsidian's « + » on the phone (`Palette.AddButton`): Helpy's « new task for today ».
struct AddTaskButton: View {
    let size: CGFloat

    var body: some View {
        Button(intent: OpenInObsidianIntent(url: ObsidianLink.newTask.url)) {
            Text("+")
                .font(HelpyFont.text.size(size * 0.46)).foregroundStyle(Palette.AddButton.ink)
                .frame(width: size, height: size)
                .background(Circle().fill(paint.shadow(.inner(color: Palette.AddButton.pool.opacity(Palette.AddButton.poolStrength),
                                                               radius: Palette.AddButton.poolWidth / 2))))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Nouvelle tâche")
    }

    private var paint: LinearGradient {
        let radians = Palette.AddButton.angle * .pi / 180
        let (dx, dy) = (sin(radians) / 2, -cos(radians) / 2)
        return LinearGradient(colors: [Palette.AddButton.paint, Palette.AddButton.paintDeep],
                              startPoint: UnitPoint(x: 0.5 - dx, y: 0.5 - dy), endPoint: UnitPoint(x: 0.5 + dx, y: 0.5 + dy))
    }
}
