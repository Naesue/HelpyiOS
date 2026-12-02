import XCTest
@testable import HelpyCore

final class SigningProfileTests: XCTestCase {
    /// A real profile wraps its XML in binary signature bytes on both sides.
    func envelope(_ plist: String) -> Data {
        Data([0x30, 0x80, 0x06, 0x09]) + Data(plist.utf8) + Data([0xA0, 0x82, 0x00])
    }

    func plist(expiring date: String) -> String {
        """
        <?xml version="1.0" encoding="UTF-8"?>
        <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
        <plist version="1.0"><dict>
        <key>ExpirationDate</key><date>\(date)</date>
        <key>Name</key><string>Test profile</string>
        </dict></plist>
        """
    }

    func testReadsTheExpiryOutOfTheSignedEnvelope() throws {
        let profile = try SigningProfile.parse(envelope(plist(expiring: "2027-12-02T23:13:58Z")))
        XCTAssertEqual(profile.expirationDate, ISO8601DateFormatter().date(from: "2027-12-02T23:13:58Z"))
    }

    func testCountsWholeCalendarDaysAndWarnsInTheLastTwoWeeks() throws {
        let profile = try SigningProfile.parse(envelope(plist(expiring: "2026-12-20T11:00:00Z")))
        XCTAssertEqual(profile.daysLeft(from: Fixtures.date(2026, 12, 3, 23, 0), calendar: Fixtures.calendar), 17)
        XCTAssertFalse(profile.isExpiringSoon(at: Fixtures.date(2026, 12, 5), calendar: Fixtures.calendar))
        XCTAssertTrue(profile.isExpiringSoon(at: Fixtures.date(2026, 12, 6), calendar: Fixtures.calendar))
        XCTAssertEqual(profile.daysLeft(from: Fixtures.date(2026, 12, 21), calendar: Fixtures.calendar), -1)
    }

    func testDataWithoutAPropertyListFailsLoud() {
        XCTAssertThrowsError(try SigningProfile.parse(Data([0x30, 0x80]))) {
            XCTAssertEqual($0 as? HelpyError, .signingProfileUnreadable("pas de liste XML"))
        }
    }

    func testProfileWithoutExpiryFailsLoud() {
        let noExpiry = plist(expiring: "2027-01-01T00:00:00Z").replacingOccurrences(of: "ExpirationDate", with: "CreationDate")
        XCTAssertThrowsError(try SigningProfile.parse(envelope(noExpiry))) {
            XCTAssertEqual($0 as? HelpyError, .signingProfileUnreadable("ExpirationDate absent"))
        }
    }
}
