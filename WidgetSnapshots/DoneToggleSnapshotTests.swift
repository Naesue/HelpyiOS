import SwiftUI
import XCTest

/// Each tile's done circle, unticked then ticked. The tick a touch shows is the system's own
/// optimistic state, so it is drawn here through the style, as WidgetKit draws it.
@MainActor
final class DoneToggleSnapshotTests: XCTestCase {
    func testBothStatesOfEachTilesCircle() throws {
        try SnapshotRenderer.render("cocher", size: SnapshotRenderer.small) { DoneToggles() }
    }
}

private struct DoneToggles: View {
    let lessive = TileTask(name: "Lessive", path: "Tâches/Lessive.md", level: 4)

    var body: some View {
        HStack(spacing: 0) {
            VStack(spacing: 24) {
                ForEach([false, true], id: \.self) { isOn in
                    Toggle(isOn: .constant(isOn)) { Text("Terminer") }
                        .toggleStyle(DoneToggleStyle(size: 20, unticked: Ring(colour: lessive.colours.face)))
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Palette.paper)
            VStack(spacing: 24) {
                ForEach([false, true], id: \.self) { isOn in
                    Toggle(isOn: .constant(isOn)) { Text("Terminer") }
                        .toggleStyle(DoneToggleStyle(size: 34, unticked: InkCheck()))
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Tint(colours: lessive.colours))
        }
    }
}
