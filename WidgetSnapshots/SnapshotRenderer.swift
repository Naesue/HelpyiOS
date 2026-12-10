import CoreText
import SwiftUI
import UIKit
import XCTest

/// Renders a widget view to `$SNAPSHOT_DIR/<name>-<light|dark>.png` at scale 3, clipped like a
/// home-screen tile. CI uploads that folder as `Helpy-snapshots`.
@MainActor
enum SnapshotRenderer {
    static let small = CGSize(width: 170, height: 170)
    static let medium = CGSize(width: 364, height: 170)
    static let large = CGSize(width: 364, height: 382)

    static func render<Content: View>(_ name: String, size: CGSize, @ViewBuilder content: () -> Content) throws {
        try BundledFonts.registered.get()
        let folder = try outputFolder()
        for scheme in [ColorScheme.light, .dark] {
            let tile = content()
                .frame(width: size.width, height: size.height)
                .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                .environment(\.colorScheme, scheme)
            let renderer = ImageRenderer(content: tile)
            renderer.scale = 3
            let png = try XCTUnwrap(renderer.uiImage?.pngData(), "\(name): ImageRenderer drew nothing")
            try png.write(to: folder.appendingPathComponent("\(name)-\(scheme == .dark ? "dark" : "light").png"))
        }
    }

    /// CI passes it as `TEST_RUNNER_SNAPSHOT_DIR`, which reaches the simulator without its prefix.
    private static func outputFolder() throws -> URL {
        let path = try XCTUnwrap(ProcessInfo.processInfo.environment["SNAPSHOT_DIR"], "SNAPSHOT_DIR is not set")
        let folder = URL(fileURLWithPath: path, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }
}

/// `UIAppFonts` registers the fonts in the widget extension only, so the test bundle registers its
/// own copies. `Font.custom` would draw the system font for a missing face, so each must resolve.
private enum BundledFonts {
    private final class BundleToken {}

    static let registered = Result<Void, Error> {
        let bundle = Bundle(for: BundleToken.self)
        for url in bundle.urls(forResourcesWithExtension: "ttf", subdirectory: nil) ?? [] {
            var error: Unmanaged<CFError>?
            guard CTFontManagerRegisterFontsForURL(url as CFURL, .process, &error) else {
                throw error!.takeRetainedValue()
            }
        }
        let missing = HelpyFont.allCases.filter { UIFont(name: $0.rawValue, size: 12) == nil }
        guard missing.isEmpty else {
            throw SnapshotError("not registered in \(bundle.bundlePath): \(missing.map(\.rawValue))")
        }
    }
}

struct SnapshotError: LocalizedError {
    let errorDescription: String?

    init(_ message: String) {
        errorDescription = message
    }
}
