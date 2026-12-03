import Foundation

/// The Helpy build whose sources the vault holds, as Helpy's bundle manifest dates it
/// (`generated` in `_app/CustomJS/dist/bundle.json`, which Obsidian Sync carries with them).
/// Until the phone's Obsidian syncs, the vault keeps an older Helpy than the bridge was written
/// for, and its failure (« container.bootstrapFor is not a function ») says nothing of that:
/// the date does.
enum HelpyBuild {
    static let manifestPath = "_app/CustomJS/dist/bundle.json"

    private struct Manifest: Decodable {
        let generated: String
    }

    /// Runs `body`; a failure of Helpy's code comes back naming the build it came from, in `zone`.
    static func dating<T>(failuresIn files: VaultFiles, zone: TimeZone = .current, _ body: () throws -> T) throws -> T {
        do {
            return try body()
        } catch HelpyError.helpyCodeFailed(let message) {
            throw failure(message, in: files, zone: zone)
        }
    }

    /// An unreadable manifest is its own failure, Helpy's message kept, never a missing date.
    private static func failure(_ message: String, in files: VaultFiles, zone: TimeZone) -> HelpyError {
        do {
            return try .helpyCodeFailedInBuild(message, built: text(of: generated(in: files), in: zone))
        } catch {
            return .helpyCodeFailedInUnknownBuild(message, detail: HelpyError.describe(error))
        }
    }

    private static func generated(in files: VaultFiles) throws -> Date {
        let manifest = try JSONDecoder().decode(Manifest.self, from: Data(files.read(manifestPath).utf8))
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        guard let date = formatter.date(from: manifest.generated) else { throw HelpyError.buildDateUnreadable(manifest.generated) }
        return date
    }

    /// « 2 déc. 23:59 ».
    private static func text(of date: Date, in zone: TimeZone) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "fr_FR")
        formatter.timeZone = zone
        formatter.dateFormat = "d MMM HH:mm"
        return formatter.string(from: date)
    }
}
