import Foundation

/// The signing profile iloader embeds in each bundle. Its expiry is when the app stops opening.
public struct SigningProfile: Equatable {
    /// Days before expiry when the widget starts warning.
    public static let warningDays = 14

    public let expirationDate: Date

    public static func embedded(in bundle: Bundle = .main) throws -> SigningProfile {
        guard let url = bundle.url(forResource: "embedded", withExtension: "mobileprovision") else {
            throw HelpyError.signingProfileMissing
        }
        return try parse(Data(contentsOf: url))
    }

    /// The profile is a signed envelope around a plain XML property list; read the list.
    static func parse(_ data: Data) throws -> SigningProfile {
        guard let start = data.range(of: Data("<?xml".utf8)),
              let end = data.range(of: Data("</plist>".utf8), in: start.lowerBound..<data.endIndex) else {
            throw HelpyError.signingProfileUnreadable("pas de liste XML")
        }
        let plist = try PropertyListSerialization.propertyList(from: data[start.lowerBound..<end.upperBound], format: nil)
        guard let date = (plist as? [String: Any])?["ExpirationDate"] as? Date else {
            throw HelpyError.signingProfileUnreadable("ExpirationDate absent")
        }
        return SigningProfile(expirationDate: date)
    }

    /// Whole calendar days from `now` to the expiry day; 0 on the day itself, negative after.
    public func daysLeft(from now: Date, calendar: Calendar = .current) -> Int {
        calendar.dateComponents([.day], from: calendar.startOfDay(for: now), to: calendar.startOfDay(for: expirationDate)).day!
    }

    public func isExpiringSoon(at now: Date, calendar: Calendar = .current) -> Bool {
        daysLeft(from: now, calendar: calendar) <= Self.warningDays
    }
}
