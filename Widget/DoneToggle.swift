import AppIntents
import SwiftUI
import WidgetKit

/// A task's circle: a touch completes the task (`CompleteTaskIntent`). The system ticks the toggle
/// at once, its optimistic state, so Helpy's done disc shows before the intent runs; the row
/// leaves on the reload, and a done that failed comes back unticked beside the red banner.
struct DoneToggle<Unticked: View>: View {
    let task: TileTask
    let size: CGFloat
    @ViewBuilder let unticked: () -> Unticked

    var body: some View {
        Toggle(isOn: false, intent: CompleteTaskIntent(path: task.path, taskName: task.name)) {
            Text("Terminer : \(task.name)")
        }
        .toggleStyle(DoneToggleStyle(size: size, unticked: unticked()))
        .accessibilityLabel("Terminer : \(task.name)")
    }
}

/// Helpy's ring, and its done disc once ticked: `.status-toggle--done` in a task row
/// (`_task-row.scss`), `$helpy-teal` with a `$neutrals-light-100` check, filled over the status
/// toggle's `transition: background $duration-150 ease`.
struct DoneToggleStyle<Unticked: View>: ToggleStyle {
    let size: CGFloat
    let unticked: Unticked

    func makeBody(configuration: Configuration) -> some View {
        ZStack {
            if configuration.isOn {
                Circle().fill(Palette.done)
                Image(systemName: "checkmark").font(.system(size: size / 2, weight: .bold)).foregroundStyle(Palette.onDone)
            } else {
                unticked
            }
        }
        .frame(width: size, height: size)
        .animation(.timingCurve(0.25, 0.1, 0.25, 1, duration: 0.15), value: configuration.isOn)
    }
}

/// Helpy's `task-row-complete` (`_task-row.scss`): once the reload drops a ticked row, it fades
/// out sliding 8 pt right, over 200 ms ease-in held for its first quarter, and the rows below
/// move up into its place.
extension AnyTransition {
    static var taskDone: AnyTransition {
        .asymmetric(insertion: .opacity, removal: .opacity.combined(with: .offset(x: 8)))
    }
}

extension Animation {
    static var taskDone: Animation {
        .easeIn(duration: 0.15).delay(0.05)
    }
}
