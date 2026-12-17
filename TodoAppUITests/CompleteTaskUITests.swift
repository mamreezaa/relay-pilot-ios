import XCTest

@MainActor
final class CompleteTaskUITests: XCTestCase {
    private static let twoTodos = #"[{"id":1,"title":"Buy milk","done":false},{"id":2,"title":"Call mom","done":true}]"#
    private static let milkDone = #"{"id":1,"title":"Buy milk","done":true}"#
    private static let doneSymbol = "checkmark.circle.fill"

    private func waitForValue(_ element: XCUIElement, _ value: String, timeout: TimeInterval) -> Bool {
        let expectation = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "value == %@", value), object: element)
        return XCTWaiter().wait(for: [expectation], timeout: timeout) == .completed
    }

    func testAC29TappingOpenRowCompletesItInPlace() throws {
        let (server, url) = try startServer()
        server.stub("GET", "/todos", .init(status: 200, body: Self.twoTodos))
        server.stub("POST", "/todos/1/complete", .init(status: 200, body: Self.milkDone))

        let app = launchApp(apiBaseURL: url)
        let title1 = element(app, "todo-title-1")
        XCTAssertTrue(title1.waitForExistence(timeout: 10), "list did not load")
        XCTAssertLessThan(title1.frame.maxX, app.frame.width * 0.6,
                          "title must end left of the tap point so the tap lands outside the text")
        XCTAssertGreaterThan(app.buttons["edit-todo-1"].frame.minX, app.frame.width * 0.6,
                             "pencil must start right of the tap point so the tap lands outside it")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.6, dy: 0))
            .withOffset(CGVector(dx: 0, dy: title1.frame.midY)).tap()

        XCTAssertTrue(waitForValue(element(app, "todo-icon-1"), Self.doneSymbol, timeout: 10),
                      "row did not take the done look")
        XCTAssertLessThan(element(app, "todo-title-1").frame.minY, element(app, "todo-title-2").frame.minY,
                          "row lost its place")
        XCTAssertEqual(server.requestCount("POST", "/todos/1/complete"), 1)
        XCTAssertEqual(server.requestCount("GET", "/todos"), 1, "list must not be refetched")

        keepScreenshot(app, named: "AC29 task completed")
    }

    func testAC30TappingDoneRowDoesNothing() throws {
        let (server, url) = try startServer()
        server.stub("GET", "/todos", .init(status: 200, body: Self.twoTodos))

        let app = launchApp(apiBaseURL: url)
        let title2 = element(app, "todo-title-2")
        XCTAssertTrue(title2.waitForExistence(timeout: 10), "list did not load")
        title2.tap()
        pause(seconds: 1)

        XCTAssertTrue(server.recordedRequests.filter { $0.method == "POST" }.isEmpty,
                      "no POST expected when tapping a done row")
        XCTAssertEqual(element(app, "todo-icon-2").value as? String, Self.doneSymbol)

        keepScreenshot(app, named: "AC30 done row unchanged")
    }

    func testAC31RepeatTapsOnRowSendOneComplete() throws {
        let (server, url) = try startServer()
        server.stub("GET", "/todos", .init(status: 200, body: Self.twoTodos))
        // Spec example uses 2 s; 5 s leaves room for three XCUITest taps.
        server.stub("POST", "/todos/1/complete", .init(status: 200, body: Self.milkDone, delay: 5))

        let app = launchApp(apiBaseURL: url)
        let title1 = element(app, "todo-title-1")
        XCTAssertTrue(title1.waitForExistence(timeout: 10), "list did not load")
        title1.tap()
        title1.tap()
        title1.tap()

        // All taps must land while the request is still in flight (R21).
        XCTAssertEqual(server.requestCount("POST", "/todos/1/complete"), 1)
        XCTAssertEqual(element(app, "todo-icon-1").value as? String, "circle",
                       "taps must land before the response")

        XCTAssertTrue(waitForValue(element(app, "todo-icon-1"), Self.doneSymbol, timeout: 15),
                      "row did not take the done look")
        XCTAssertEqual(server.requestCount("POST", "/todos/1/complete"), 1)

        keepScreenshot(app, named: "AC31 one complete")
    }
}
