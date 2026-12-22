import XCTest
@testable import TodoApp

final class TaskProgressTests: XCTestCase {
    /// The progress of `total` tasks of which the first `done` are done.
    private func progress(_ done: Int, of total: Int) throws -> TaskProgress {
        let todos = (1...total).map { Todo(id: $0, title: "Task \($0)", done: $0 <= done) }
        return try XCTUnwrap(TaskProgress(todos))
    }

    func testAC236PercentageIsRoundedDown() throws {
        let cases = [(1, 3, 33), (2, 3, 66), (29, 50, 58), (1, 200, 0), (199, 200, 99), (200, 200, 100)]
        for (done, total, percent) in cases {
            XCTAssertEqual(try progress(done, of: total).percent, percent, "\(done) of \(total)")
        }
    }

    func testAC235CountsEveryTaskAlsoOfAMissingGroup() throws {
        let progress = try XCTUnwrap(TaskProgress([
            Todo(id: 1, title: "Buy milk", done: false, groupId: 1),
            Todo(id: 2, title: "Buy bread", done: false, groupId: 1),
            Todo(id: 3, title: "Eggs", done: true, groupId: 1),
            Todo(id: 4, title: "Call mom", done: false),
            Todo(id: 5, title: "Pay rent", done: false),
            Todo(id: 6, title: "Lost", done: false, groupId: 99),
        ]))
        XCTAssertEqual(progress.done, 1)
        XCTAssertEqual(progress.total, 6)
        XCTAssertEqual(progress.percent, 16)
    }

    func testAC234TextIsSingularForOneTask() {
        XCTAssertEqual(Copy.progressCount(done: 0, total: 1), "0 of 1 task done")
        XCTAssertEqual(Copy.progressCount(done: 1, total: 1), "1 of 1 task done")
        XCTAssertEqual(Copy.progressCount(done: 1, total: 5), "1 of 5 tasks done")
        XCTAssertEqual(Copy.progressCount(done: 0, total: 3), "0 of 3 tasks done")
    }

    func testAC246ValueHoldsPercentageAndCount() throws {
        XCTAssertEqual(Copy.progressName, "Tasks done")
        XCTAssertEqual(Copy.progressPercent(20), "20%")
        XCTAssertEqual(Copy.progressValue(try progress(1, of: 5)), "20%, 1 of 5 tasks done")
    }

    func testAC244NoProgressWithoutTasks() {
        XCTAssertNil(TaskProgress([]))
    }
}
