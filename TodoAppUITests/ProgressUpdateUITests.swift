import XCTest

/// When the progress line changes, and when there is none.
@MainActor
final class ProgressUpdateUITests: XCTestCase {
    private static let milkDone = #"{"id":1,"title":"Buy milk","done":true,"groupId":1}"#
    private static let mom = #"{"id":4,"title":"Call mom","done":false,"groupId":null}"#
    private static let home = #"{"id":3,"name":"Home"}"#
    private static let riceCreated = StubServer.Response(
        status: 201, body: #"{"id":6,"title":"Rice","done":false,"groupId":null}"#)

    private func add(_ app: XCUIApplication, _ title: String) {
        type(app, title, into: "new-task-field")
        app.buttons["add-button"].tap()
    }

    func testAC239AddingUpdatesTheLine() throws {
        let (server, url) = try startServer()
        server.stub("POST", "/todos", Self.riceCreated)
        let app = launchShare(server, url)

        add(app, "Rice")
        assertProgress(app, "16%, 1 of 6 tasks done")
        dismissKeyboard(app)
        keepScreenshot(app, named: "qa-AC239")
    }

    func testAC240CompletingUpdatesTheLine() throws {
        let (server, url) = try startServer()
        server.stub("POST", "/todos/1/complete", .init(status: 200, body: Self.milkDone))
        let app = launchShare(server, url)

        element(app, "todo-title-1").tap()
        assertProgress(app, "40%, 2 of 5 tasks done")
        let line = element(app, "progress-line").frame
        let twoFifths = line.minX + line.width * 2 / 5
        assertBar(app, line, atX: twoFifths - 2, is: ProgressBar.fill, "left of two fifths")
        assertBar(app, line, atX: twoFifths + 2, is: ProgressBar.track, "right of two fifths")
        keepScreenshot(app, named: "qa-AC240")
    }

    func testAC242DeletingUpdatesTheLine() throws {
        let (server, url) = try startServer()
        server.stub("DELETE", "/todos/4", .init(status: 200, body: Self.mom))
        server.stub("DELETE", "/todos/3", .init(
            status: 200, body: #"{"id":3,"title":"Eggs","done":true,"groupId":1}"#))
        let app = launchShare(server, url)

        app.buttons["Delete Call mom"].tap()
        assertProgress(app, "25%, 1 of 4 tasks done", "after an open task")
        keepScreenshot(app, named: "AC242 open task deleted")

        app.buttons["Delete Eggs"].tap()
        assertProgress(app, "0%, 0 of 3 tasks done", "after a done task")
        keepScreenshot(app, named: "qa-AC242")
    }

    func testAC243DeletingAGroupUpdatesTheLineAndCancelDoesNot() throws {
        let (server, url) = try startServer()
        server.stub("DELETE", "/groups/1", .init(status: 200, body: #"{"id":1,"name":"Groceries"}"#))
        let app = launchShare(server, url)

        let question = openQuestion(app, "Groceries")
        question.buttons["Cancel"].tap()
        XCTAssertTrue(question.waitForNonExistence(timeout: 5), "the question stays")
        pause(seconds: 1) // a delete would be sent and answered by now
        assertProgress(app, "20%, 1 of 5 tasks done", "after Cancel")
        keepScreenshot(app, named: "AC243 after Cancel")

        confirmGroceriesDelete(app, openQuestion(app, "Groceries"))
        assertProgress(app, "0%, 0 of 2 tasks done", "after Delete group")
        keepScreenshot(app, named: "qa-AC243")
    }

    func testAC244LineIsHiddenWithoutTasks() throws {
        let (server, url) = try startServer()
        server.stub("DELETE", "/todos/4", .init(status: 200, body: Self.mom))
        server.stub("DELETE", "/groups/3", .init(status: 200, body: Self.home))
        server.stub("POST", "/todos", Self.riceCreated)
        let app = launchList(server, url, groups: "[\(Self.home)]", todos: "[\(Self.mom)]")
        assertProgress(app, "0%, 0 of 1 task done", "at launch")
        let line = element(app, "progress-line")

        app.buttons["Delete Call mom"].tap()
        XCTAssertTrue(line.waitForNonExistence(timeout: 10), "the line stays without tasks")
        XCTAssertEqual(element(app, "group-empty-3").label, "No tasks in this group.")
        keepScreenshot(app, named: "qa-AC244")

        app.buttons["Delete Home"].tap()
        XCTAssertTrue(staticText(app, "Nothing to do. Add your first task.").waitForExistence(timeout: 10),
                      "no empty state")
        XCTAssertFalse(line.exists, "the line shows with the empty state")
        keepScreenshot(app, named: "AC244 empty state")

        add(app, "Rice")
        assertProgress(app, "0%, 0 of 1 task done", "after Rice")
    }

    func testAC245HiddenLineTakesNoSpace() throws {
        let (server, url) = try startServer()
        server.stub("GET", "/todos", .init(status: 200, body: "[]"))
        let app = launchApp(apiBaseURL: url)

        XCTAssertTrue(element(app, "empty-state").waitForExistence(timeout: 10), "no empty state")
        XCTAssertFalse(element(app, "progress-line").exists, "a line without tasks")
        XCTAssertEqual(app.textFields["new-task-field"].frame.minY - app.staticTexts["app-title"].frame.maxY, 12,
                       accuracy: 1, "title to add row")
        keepScreenshot(app, named: "qa-AC245")
    }

    func testAC250LineWaitsForTheAnswer() throws {
        let delay: TimeInterval = 5
        let (server, url) = try startServer()
        server.stub("POST", "/todos/1/complete", .init(status: 200, body: Self.milkDone, delay: delay))
        let app = launchShare(server, url)

        let tapped = Date()
        element(app, "todo-title-1").tap()
        for _ in 0..<30 where server.requestCount("POST", "/todos/1/complete") == 0 { pause(seconds: 0.1) }
        XCTAssertEqual(server.requestCount("POST", "/todos/1/complete"), 1, "nothing was sent")
        assertProgress(app, "20%, 1 of 5 tasks done", "during the wait")
        keepScreenshot(app, named: "qa-AC250")
        XCTAssertLessThan(Date().timeIntervalSince(tapped), delay, "the answer came before the checks ended")

        assertProgress(app, "40%, 2 of 5 tasks done", "after the answer")
        keepScreenshot(app, named: "AC250 after the answer")
    }

    func testAC251NoLineWhileLoading() throws {
        let (server, url) = try startServer()
        server.stub("GET", "/todos", .init(status: 200, body: "[\(Self.mom)]", delay: 6))
        let app = launchApp(apiBaseURL: url)

        XCTAssertTrue(element(app, "loading").waitForExistence(timeout: 5), "not loading")
        XCTAssertFalse(element(app, "progress-line").exists, "a line while loading")
        keepScreenshot(app, named: "AC251 loading")
        XCTAssertTrue(element(app, "loading").exists, "loading ended before the checks did")

        assertProgress(app, "0%, 0 of 1 task done", "after loading")
    }

    func testAC251NoLineWhenTheServerIsDown() throws {
        let (server, url) = try startServer()
        server.stub("POST", "/todos/1/complete", .init(status: 500, body: "{}"))
        let app = launchShare(server, url)
        assertProgress(app, "20%, 1 of 5 tasks done")

        element(app, "todo-title-1").tap()
        XCTAssertTrue(staticText(app, "Can't reach the server").waitForExistence(timeout: 10), "no server-down text")
        XCTAssertFalse(element(app, "progress-line").exists, "a line while the server is down")
        keepScreenshot(app, named: "AC251 server down")
    }

    func testAC251RejectedAddKeepsTheLine() throws {
        let (server, url) = try startServer()
        server.stub("POST", "/todos", .init(status: 400, body: #"{"error":"title must be 1-200 characters"}"#))
        let app = launchShare(server, url)

        add(app, "Rice")
        XCTAssertTrue(staticText(app, "title must be 1-200 characters").waitForExistence(timeout: 10), "no message")
        assertProgress(app, "20%, 1 of 5 tasks done")
        dismissKeyboard(app)
        keepScreenshot(app, named: "qa-AC251")
    }

    func testAC258NoNewRequests() throws {
        let (server, url) = try startServer()
        server.stub("POST", "/todos/1/complete", .init(status: 200, body: Self.milkDone))
        let app = launchShare(server, url)

        element(app, "todo-title-1").tap()
        assertProgress(app, "40%, 2 of 5 tasks done")
        pause(seconds: 1) // another request would be sent by now
        XCTAssertEqual(sortedRequests(server), ["GET /groups", "GET /todos", "POST /todos/1/complete"])
        keepScreenshot(app, named: "qa-AC258")
    }
}
