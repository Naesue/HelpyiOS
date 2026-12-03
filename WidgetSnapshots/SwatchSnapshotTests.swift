import SwiftUI
import XCTest

/// Helpy's faces and colours as the widget draws them, to hold against the maquette.
@MainActor
final class SwatchSnapshotTests: XCTestCase {
    func testSwatch() throws {
        try SnapshotRenderer.render("swatch", size: SnapshotRenderer.large) { Swatch() }
    }
}

private struct Swatch: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(HelpyFont.allCases, id: \.self) { face in
                Text("\(face.rawValue) 16:30").font(face.size(17)).foregroundStyle(Palette.ink)
            }
            ForEach(Palette.importance.indices, id: \.self) { level in
                ImportanceStrip(level: level, colours: Palette.importance[level])
            }
            HStack(spacing: 6) {
                Chip(colour: Palette.titleInk)
                Chip(colour: Palette.mutedInk)
                Chip(colour: Palette.hairline)
                Chip(colour: Palette.nowLine)
                Chip(colour: Palette.OverduePill.from)
                Chip(colour: Palette.OverduePill.to)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Palette.paper)
    }
}

/// One level's base, accent and face, side by side.
private struct ImportanceStrip: View {
    let level: Int
    let colours: Palette.Importance

    var body: some View {
        HStack(spacing: 6) {
            Text("\(level)").font(HelpyFont.bold.size(15)).foregroundStyle(Palette.ink).frame(width: 14)
            Chip(colour: colours.base)
            Chip(colour: colours.accent)
            Chip(colour: colours.face)
        }
    }
}

private struct Chip: View {
    let colour: Color

    var body: some View {
        RoundedRectangle(cornerRadius: 6).fill(colour).frame(width: 40, height: 28)
    }
}
