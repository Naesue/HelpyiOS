import XCTest

/// How many rows of each section (« En retard », « Sans heure », « Continuer ») the large tile's
/// column holds: each row counts at its own slot, so one-line rows leave room for more than
/// two-line rows do, and the rows fill in order until the first that does not fit.
final class ListFoldTests: XCTestCase {
    let column: CGFloat = 290
    let threeLate: [CGFloat] = [RowSlot.twoLines, RowSlot.twoLines, RowSlot.twoLines]

    func testOneLineRowsFitWhereTwoLineRowsDoNot() {
        let twoLines = ListFold(sections: [threeLate, Array(repeating: RowSlot.twoLines, count: 4)], height: column)
        let oneLine = ListFold(sections: [threeLate, Array(repeating: RowSlot.oneLine, count: 4)], height: column)
        XCTAssertEqual([twoLines.shown[1], twoLines.hidden], [1, 3])
        XCTAssertEqual([oneLine.shown[1], oneLine.hidden], [2, 2])
    }

    func testEverythingFitsAndNothingIsHidden() {
        let fold = ListFold(sections: [[RowSlot.oneLine], [RowSlot.oneLine]], height: column)
        XCTAssertEqual(fold.shown, [1, 1])
        XCTAssertEqual(fold.hidden, 0)
    }

    func testARowThatDoesNotFitStaysOutWhole() {
        let fold = ListFold(sections: [[RowSlot.twoLines], []], height: ListFold.firstCaption + RowSlot.twoLines - 1)
        XCTAssertEqual([fold.shown[0], fold.hidden], [0, 1])
    }

    func testEachLaterSectionPaysItsCaption() {
        let three: [[CGFloat]] = [[RowSlot.oneLine], [RowSlot.oneLine], [RowSlot.oneLine]]
        let room = ListFold.firstCaption + 2 * ListFold.laterCaption + 3 * RowSlot.oneLine
        let fits = ListFold(sections: three, height: room)
        let short = ListFold(sections: three, height: room - 1)
        XCTAssertEqual(fits.shown, [1, 1, 1])
        XCTAssertEqual(fits.hidden, 0)
        XCTAssertEqual(short.shown, [1, 1, 0])
        XCTAssertEqual(short.hidden, 1)
    }

    func testThreeSectionsFoldIntoNDePlus() {
        let fold = ListFold(sections: [threeLate, [RowSlot.oneLine, RowSlot.oneLine], [RowSlot.oneLine, RowSlot.oneLine, RowSlot.oneLine]], height: column)
        XCTAssertEqual(fold.shown, [3, 2, 0])
        XCTAssertEqual(fold.hidden, 3)
    }

    func testALaterSectionNeverShowsWhileAnEarlierOneHidesRows() {
        let fold = ListFold(sections: [[], [RowSlot.twoLines], [RowSlot.oneLine]], height: ListFold.firstCaption + RowSlot.oneLine + 4)
        XCTAssertEqual(fold.shown, [0, 0, 0])
        XCTAssertEqual(fold.hidden, 2)
    }
}
