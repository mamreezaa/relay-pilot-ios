import XCTest

@MainActor
final class AddTaskUITests: XCTestCase {
    private static let oneTodo = #"[{"id":1,"title":"Call mom","done":false}]"#
    private static let milkCreated = #"{"id":2,"title":"Buy milk","done":false}"#

    func testAC25AddShowsNewTaskAtBottomWithEmptyCircleAndClearsField() throws {
        let (server, url) = try startServer()
        server.stub("GET", "/todos", .init(status: 200, body: Self.oneTodo))
        server.stub("POST", "/todos", .init(status: 201, body: Self.milkCreated))

        let app = launchApp(apiBaseURL: url)
        let title1 = element(app, "todo-title-1")
        XCTAssertTrue(title1.waitForExistence(timeout: 10), "list did not load")

        let field = element(app, "new-task-field")
        XCTAssertTrue(field.waitForExistence(timeout: 5), "new task field missing")
        field.tap()
        field.typeText("Buy milk")
        element(app, "add-button").tap()

        let title2 = element(app, "todo-title-2")
        XCTAssertTrue(title2.waitForExistence(timeout: 10), "new task did not appear")
        XCTAssertEqual(title2.label, "Buy milk")
        XCTAssertGreaterThan(title2.frame.minY, title1.frame.minY, "new task is not at the bottom")
        XCTAssertEqual(element(app, "todo-icon-2").value as? String, "circle")
        XCTAssertEqual(server.requestCount("POST", "/todos"), 1)
        XCTAssertEqual(postBodies(server), [#"{"title":"Buy milk"}"#])
        XCTAssertEqual(element(app, "new-task-field").value as? String, "New task", "field was not cleared")

        keepScreenshot(app, named: "AC25 task added")
    }

    func testAC26EmptyOrWhitespaceTitleSendsNothing() throws {
        let (server, url) = try startServer()
        server.stub("GET", "/todos", .init(status: 200, body: Self.oneTodo))
        server.stub("POST", "/todos", .init(status: 201, body: Self.milkCreated))

        let app = launchApp(apiBaseURL: url)
        XCTAssertTrue(element(app, "todo-title-1").waitForExistence(timeout: 10), "list did not load")

        let field = element(app, "new-task-field")
        XCTAssertTrue(field.waitForExistence(timeout: 5), "new task field missing")
        let add = element(app, "add-button")
        add.tap()
        field.tap()
        field.typeText("   ")
        add.tap()
        pause(seconds: 1)

        XCTAssertEqual(server.requestCount("POST", "/todos"), 0, "nothing should be sent")
        let rows = todoTitleRows(app)
        XCTAssertEqual(rows.count, 1, "list must be unchanged")
        XCTAssertFalse(element(app, "add-error").exists, "no message expected")

        keepScreenshot(app, named: "AC26 nothing sent")
    }

    func testAC27AddSendsTrimmedTitleAndIsNotOptimistic() throws {
        let (server, url) = try startServer()
        server.stub("GET", "/todos", .init(status: 200, body: Self.oneTodo))
        // Spec example uses 2 s; 4 s leaves room for the check.
        server.stub("POST", "/todos", .init(status: 201, body: Self.milkCreated, delay: 4))

        let app = launchApp(apiBaseURL: url)
        XCTAssertTrue(element(app, "todo-title-1").waitForExistence(timeout: 10), "list did not load")

        let field = element(app, "new-task-field")
        XCTAssertTrue(field.waitForExistence(timeout: 5), "new task field missing")
        field.tap()
        // One trailing space, not two: iOS turns a double space after a word into ". ".
        field.typeText("  Buy milk ")
        element(app, "add-button").tap()

        let title2 = element(app, "todo-title-2")
        XCTAssertFalse(title2.waitForExistence(timeout: 1.5), "task must not appear before the server answers")
        keepScreenshot(app, named: "AC27 in flight")

        XCTAssertTrue(title2.waitForExistence(timeout: 10), "task did not appear after the response")
        XCTAssertEqual(postBodies(server), [#"{"title":"Buy milk"}"#])

        keepScreenshot(app, named: "AC27 task added")
    }

    func testAC28RejectedTitleShowsAPIMessageKeepsTextAndEditingHidesIt() throws {
        let (server, url) = try startServer()
        server.stub("GET", "/todos", .init(status: 200, body: Self.oneTodo))
        server.stub("POST", "/todos", .init(status: 400, body: #"{"error":"title must be 1-200 characters"}"#))

        let app = launchApp(apiBaseURL: url)
        XCTAssertTrue(element(app, "todo-title-1").waitForExistence(timeout: 10), "list did not load")

        let field = element(app, "new-task-field")
        XCTAssertTrue(field.waitForExistence(timeout: 5), "new task field missing")
        let tooLong = String(repeating: "a", count: 201)
        field.tap()
        field.typeText(tooLong)
        // Keyboard auto-capitalization may alter the typed text; compare case-insensitively.
        let typed = try XCTUnwrap(field.value as? String)
        XCTAssertEqual(typed.count, 201)
        XCTAssertEqual(typed.lowercased(), tooLong)
        element(app, "add-button").tap()

        XCTAssertTrue(staticText(app, "title must be 1-200 characters").waitForExistence(timeout: 10),
                      "API message not shown")
        XCTAssertEqual(element(app, "new-task-field").value as? String, typed, "typed text must be kept")
        let rows = todoTitleRows(app)
        XCTAssertEqual(rows.count, 1, "list must be unchanged")
        keepScreenshot(app, named: "AC28 message")

        XCTAssertTrue(field.value(forKey: "hasKeyboardFocus") as? Bool ?? false, "field lost focus after Add")
        element(app, "new-task-field").coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.5)).tap()
        element(app, "new-task-field").typeText(XCUIKeyboardKey.delete.rawValue)

        XCTAssertTrue(staticText(app, "title must be 1-200 characters").waitForNonExistence(timeout: 5),
                      "message must hide when the text is edited")
        XCTAssertEqual(element(app, "new-task-field").value as? String, String(typed.dropLast()))

        keepScreenshot(app, named: "AC28 message hidden")
    }

    func testAC31RepeatAddTapsSendOnePost() throws {
        let (server, url) = try startServer()
        server.stub("GET", "/todos", .init(status: 200, body: Self.oneTodo))
        // Spec example uses 2 s; 5 s leaves room for three XCUITest taps.
        server.stub("POST", "/todos", .init(status: 201, body: Self.milkCreated, delay: 5))

        let app = launchApp(apiBaseURL: url)
        XCTAssertTrue(element(app, "todo-title-1").waitForExistence(timeout: 10), "list did not load")

        let field = element(app, "new-task-field")
        XCTAssertTrue(field.waitForExistence(timeout: 5), "new task field missing")
        field.tap()
        field.typeText("Buy milk")
        let add = element(app, "add-button")
        add.tap()
        add.tap()
        add.tap()

        // All taps must land while the request is still in flight (R21).
        XCTAssertFalse(element(app, "todo-title-2").exists, "taps must land before the response")

        XCTAssertTrue(element(app, "todo-title-2").waitForExistence(timeout: 15), "new task did not appear")
        XCTAssertEqual(server.requestCount("POST", "/todos"), 1)
        XCTAssertEqual(todoTitleRows(app).count, 2)

        keepScreenshot(app, named: "AC31 one add")
    }

    // MARK: - Helpers

    private func postBodies(_ server: StubServer) -> [String] {
        server.recordedRequests
            .filter { $0.method == "POST" && $0.path == "/todos" }
            .map { String(decoding: $0.body, as: UTF8.self) }
    }
}
