import SwiftUI
import WidgetKit

/// The extension's entry point, alone in its file: the `HelpyWidgetSnapshots` test bundle compiles
/// every other widget file and leaves this one out, since a test bundle has its own `main`.
@main
struct HabitWidgetBundle: WidgetBundle {
    var body: some Widget {
        HabitWidget()
        SmallTaskWidget()
        AgendaWidget()
    }
}
