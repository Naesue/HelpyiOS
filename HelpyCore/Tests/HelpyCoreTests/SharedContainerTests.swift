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

    /// Her second ■ while Helpy still stops the first: it runs once the first has finished.
    func testASecondTaskTapWaitsForTheFirst() throws {
        let container = try container()
        let steps = Steps()
        let firstHolds = DispatchSemaphore(value: 0)
        let firstDone = DispatchGroup()
        DispatchQueue.global().async(group: firstDone) {
            try? container.holdingTaskTapLock {
                steps.add("first starts")
                firstHolds.signal()
                Thread.sleep(forTimeInterval: 0.3)
                steps.add("first ends")
            }
        }
        firstHolds.wait()
        try container.holdingTaskTapLock { steps.add("second starts") }
        firstDone.wait()
        XCTAssertEqual(steps.all, ["first starts", "first ends", "second starts"])
    }
}

private final class Steps {
    private let lock = NSLock()
    private var steps: [String] = []

    var all: [String] { lock.withLock { steps } }

    func add(_ step: String) {
        lock.withLock { steps.append(step) }
    }
}
