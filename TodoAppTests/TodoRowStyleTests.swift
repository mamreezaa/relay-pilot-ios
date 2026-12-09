import XCTest
@testable import TodoApp

final class TodoRowStyleTests: XCTestCase {
    func testAC22OpenRowUsesCircleWithoutStrikethrough() {
        XCTAssertEqual(TodoRowStyle.symbolName(done: false), "circle")
        XCTAssertFalse(TodoRowStyle.isStruckThrough(done: false))
    }

    func testAC22DoneRowUsesCheckmarkCircleFillWithStrikethrough() {
        XCTAssertEqual(TodoRowStyle.symbolName(done: true), "checkmark.circle.fill")
        XCTAssertTrue(TodoRowStyle.isStruckThrough(done: true))
    }

    func testAC24AC32CopyIsExact() {
        XCTAssertEqual(Copy.emptyState, "Nothing to do. Add your first task.")
        XCTAssertEqual(Copy.serverDown, "Can't reach the server")
    }
}
