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

    func testAC157IconAndTitleColors() {
        XCTAssertEqual(TodoRowStyle.iconColor(done: false).hex, 0x8A8A90)
        XCTAssertEqual(TodoRowStyle.iconColor(done: true).hex, 0x2F5BEA)
        XCTAssertEqual(TodoRowStyle.titleColor(done: false).hex, 0x1A1A1A)
        XCTAssertEqual(TodoRowStyle.titleColor(done: true).hex, 0x6B6B70)
    }

    func testAC24AC32CopyIsExact() {
        XCTAssertEqual(Copy.emptyState, "Nothing to do. Add your first task.")
        XCTAssertEqual(Copy.serverDown, "Can't reach the server")
    }
}
