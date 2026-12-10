import AppIntents
import HelpyCore
import SwiftUI
import WidgetKit

struct HabitWidgetView: View {
    let entry: HabitEntry

    var body: some View {
        switch entry.state {
        case .loaded(let tiles):
            VStack(spacing: 6) {
                HabitGrid(tiles: tiles)
                if !entry.notices.isEmpty { FailureText(text: entry.notices.joined(separator: " · ")).frame(height: 28) }
            }
            .padding(6)
        case .failed(let message):
            FailureText(text: message)
        }
    }
}

/// Two columns, like the Scriptable widget; an odd last habit keeps its column width.
struct HabitGrid: View {
    let tiles: [HabitTile]

    var body: some View {
        if tiles.isEmpty {
            Text("Aucune habitude").font(.system(size: 14, weight: .semibold)).frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            Grid(horizontalSpacing: 6, verticalSpacing: 6) {
                ForEach(Array(stride(from: 0, to: tiles.count, by: 2)), id: \.self) { start in
                    GridRow {
                        HabitCell(tile: tiles[start])
                        if start + 1 < tiles.count { HabitCell(tile: tiles[start + 1]) } else { Color.clear }
                    }
                }
            }
        }
    }
}

struct HabitCell: View {
    let tile: HabitTile

    var body: some View {
        Button(intent: BumpHabitIntent(habitName: tile.progress.definition.name)) {
            HStack(spacing: 4) {
                Text(tile.progress.definition.icon).font(.system(size: 15))
                Text(tile.progress.displayName)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Spacer(minLength: 2)
                StatusMark(progress: tile.progress)
            }
            .padding(.horizontal, 10)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Palette.tone(at: tile.toneIndex), in: RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(.plain)
    }
}

/// A checkmark once the goal is met, a square half filled on its diagonal for a part of one (Anki's
/// half-done day is 0.5), the count while partly done, an empty square before.
struct StatusMark: View {
    let progress: HabitProgress

    var body: some View {
        if progress.isComplete {
            Image(systemName: "checkmark").font(.system(size: 15, weight: .heavy)).foregroundStyle(.white)
        } else if progress.done.rounded(.down) != progress.done {
            HalfSquare()
        } else if progress.done > 0 {
            Text(progress.done, format: .number)
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(.white)
                .padding(.vertical, 2)
                .padding(.horizontal, 6)
                .background(.white.opacity(0.25), in: RoundedRectangle(cornerRadius: 7))
        } else {
            Image(systemName: "square").font(.system(size: 20)).foregroundStyle(.white.opacity(0.4))
        }
    }
}

/// A square half filled below its diagonal. Drawn here: SF Symbols' `square.split.diagonal.fill`
/// keeps a gap along the diagonal, and at this size it reads as crossed out.
struct HalfSquare: View {
    var body: some View {
        let outline = RoundedRectangle(cornerRadius: 3.5, style: .continuous)
        LowerLeftTriangle()
            .fill(.white)
            .clipShape(outline)
            .overlay(outline.strokeBorder(.white, lineWidth: 1.6))
            .frame(width: 17, height: 17)
            .padding(1.5)
    }
}

/// The half of a rectangle below its top-left to bottom-right diagonal.
struct LowerLeftTriangle: Shape {
    func path(in rect: CGRect) -> Path {
        Path { path in
            path.move(to: CGPoint(x: rect.minX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
            path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
            path.closeSubpath()
        }
    }
}

/// Failures show on the widget itself, never as a blank or stale tile.
struct FailureText: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.system(size: 11))
            .foregroundStyle(.white)
            .minimumScaleFactor(0.6)
            .padding(8)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .background(Palette.failure, in: RoundedRectangle(cornerRadius: 10))
    }
}
