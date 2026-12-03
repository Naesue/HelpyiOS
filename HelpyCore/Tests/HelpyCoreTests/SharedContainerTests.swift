import XCTest
@testable import HelpyCore

final class SharedContainerTests: XCTestCase {
    func container() throws -> SharedContainer {
        SharedContainer(url: try Fixtures.cacheFolder())
    }

    func testATaskFailureIsKeptApartFromHabitTaps() throws {
        let container = try container()
        try container.recordTaskTap(of: "Écrire") { throw HelpyError.indexNotRewritten }
        try container.recordTap(of: "reading") {}
        XCTAssertEqual(try container.lastTaskTapFailure(), "« Écrire » : \(HelpyError.indexNotRewritten.message)")
        try container.recordTaskTap(of: "Écrire") {}
        XCTAssertNil(try container.lastTaskTapFailure())
    }
}
