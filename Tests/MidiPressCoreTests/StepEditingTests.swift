import XCTest
@testable import MidiPressCore

final class StepEditingTests: XCTestCase {
    private let us = Locale(identifier: "en_US")

    func testWaitsConvertBetweenMillisecondsAndSeconds() {
        let range = 0...600_000
        XCTAssertEqual(WaitUnit.seconds.value(of: 1500), 1.5)
        XCTAssertEqual(WaitUnit.milliseconds.value(of: 1500), 1500)
        XCTAssertEqual(WaitUnit.seconds.milliseconds(from: 1.5, in: range), 1500)
        XCTAssertEqual(WaitUnit.seconds.milliseconds(from: 0.0004, in: range), 0)
        XCTAssertEqual(WaitUnit.milliseconds.milliseconds(from: 250, in: range), 250)
        // Every whole millisecond survives being shown and typed back in seconds.
        for ms in [1, 7, 29, 333, 1001, 59_999] {
            XCTAssertEqual(WaitUnit.seconds.milliseconds(from: WaitUnit.seconds.value(of: ms), in: range), ms)
        }
    }

    func testTypedWaitsStayInRange() {
        let range = 0...600_000
        XCTAssertEqual(WaitUnit.seconds.milliseconds(from: -3, in: range), 0)
        XCTAssertEqual(WaitUnit.seconds.milliseconds(from: 1e30, in: range), 600_000)
        XCTAssertEqual(WaitUnit.seconds.milliseconds(from: .infinity, in: range), 600_000)
        XCTAssertEqual(WaitUnit.seconds.milliseconds(from: .nan, in: range), 0)
    }

    func testWaitText() {
        XCTAssertEqual(WaitUnit.milliseconds.text(1500, locale: us), "1500 ms")
        XCTAssertEqual(WaitUnit.seconds.text(1500, locale: us), "1.5 s")
        XCTAssertEqual(WaitUnit.seconds.text(2000, locale: us), "2 s")
        XCTAssertEqual(WaitUnit.seconds.text(5, locale: us), "0.005 s")
        XCTAssertEqual(Step.delay(2000).summary(waitsIn: .seconds), "Wait 2 s")
    }

    /// Three rows 30 high with 10 between them, then a taller one.
    private let rows: [ClosedRange<CGFloat>] = [0...30, 40...70, 80...110, 120...180]

    func testADraggedRowPassesANeighbourAtItsMiddle() {
        XCTAssertEqual(RowDrag.destination(of: 0, movedBy: 0, rows: rows), 0)
        XCTAssertEqual(RowDrag.destination(of: 0, movedBy: 25, rows: rows), 0)
        XCTAssertEqual(RowDrag.destination(of: 0, movedBy: 26, rows: rows), 1)
        XCTAssertEqual(RowDrag.destination(of: 0, movedBy: 1000, rows: rows), 3)
        XCTAssertEqual(RowDrag.destination(of: 3, movedBy: -24, rows: rows), 3)
        XCTAssertEqual(RowDrag.destination(of: 3, movedBy: -26, rows: rows), 2)
        XCTAssertEqual(RowDrag.destination(of: 3, movedBy: -1000, rows: rows), 0)
        XCTAssertEqual(RowDrag.destination(of: 0, movedBy: 50, rows: []), 0)
    }

    func testTheOtherRowsMakeRoom() {
        func shifts(dragging index: Int, to destination: Int) -> [CGFloat] {
            rows.indices.map { RowDrag.shift(of: $0, dragging: index, to: destination, rows: rows) }
        }
        XCTAssertEqual(shifts(dragging: 0, to: 2), [0, -40, -40, 0])
        XCTAssertEqual(shifts(dragging: 3, to: 1), [0, 70, 70, 0])
        XCTAssertEqual(shifts(dragging: 1, to: 1), [0, 0, 0, 0])
        XCTAssertEqual(RowDrag.shift(of: 0, dragging: 0, to: 0, rows: [0...30]), 0)
    }
}
