import XCTest

/// How many rows of « En retard » and « Sans heure » the large tile's column holds: each row
/// counts at its own slot, so one-line rows leave room for more than two-line rows do.
final class ListFoldTests: XCTestCase {
    let column: CGFloat = 290
    let threeLate: [CGFloat] = [RowSlot.twoLines, RowSlot.twoLines, RowSlot.twoLines]

    func testOneLineRowsFitWhereTwoLineRowsDoNot() {
        let twoLines = ListFold(late: threeLate, noHour: Array(repeating: RowSlot.twoLines, count: 4), height: column)
        let oneLine = ListFold(late: threeLate, noHour: Array(repeating: RowSlot.oneLine, count: 4), height: column)
        XCTAssertEqual([twoLines.noHour, twoLines.hidden], [1, 3])
        XCTAssertEqual([oneLine.noHour, oneLine.hidden], [2, 2])
    }

    func testEverythingFitsAndNothingIsHidden() {
        let fold = ListFold(late: [RowSlot.oneLine], noHour: [RowSlot.oneLine], height: column)
        XCTAssertEqual([fold.late, fold.noHour, fold.hidden], [1, 1, 0])
    }

    func testARowThatDoesNotFitStaysOutWhole() {
        let fold = ListFold(late: [RowSlot.twoLines], noHour: [], height: ListFold.firstCaption + RowSlot.twoLines - 1)
        XCTAssertEqual([fold.late, fold.hidden], [0, 1])
    }
}
