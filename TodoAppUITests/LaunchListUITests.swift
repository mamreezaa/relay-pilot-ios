import XCTest

@MainActor
final class LaunchListUITests: XCTestCase {
    private static let twoTodos = #"[{"id":1,"title":"Buy milk","done":false},{"id":2,"title":"Call mom","done":true}]"#

    func testAC22LaunchShowsRowsInAPIOrderWithOpenAndDoneLooks() throws {
        let (server, url) = try startServer()
        server.stub("GET", "/todos", .init(status: 200, body: Self.twoTodos))

        let app = launchApp(apiBaseURL: url)

        let title1 = element(app, "todo-title-1")
        let title2 = element(app, "todo-title-2")
        XCTAssertTrue(title1.waitForExistence(timeout: 5), "first row did not appear")
        XCTAssertEqual(title1.label, "Buy milk")
        XCTAssertTrue(title2.exists, "second row missing")
        XCTAssertEqual(title2.label, "Call mom")
        XCTAssertLessThan(title1.frame.minY, title2.frame.minY, "rows are not in API order")
        XCTAssertEqual(element(app, "todo-icon-1").value as? String, "circle")
        XCTAssertEqual(element(app, "todo-icon-2").value as? String, "checkmark.circle.fill")

        keepScreenshot(app, named: "AC22 list at launch")
    }

    func testAC23ProgressShowsDuringFetchAndListIsFetchedOnlyOnLaunch() throws {
        let (server, url) = try startServer()
        // Spec example uses 2 s; 4 s leaves room for app launch and the screenshot.
        server.stub("GET", "/todos", .init(status: 200, body: Self.twoTodos, delay: 4))

        let app = launchApp(apiBaseURL: url)

        let loading = element(app, "loading")
        XCTAssertTrue(loading.waitForExistence(timeout: 1.5), "progress indicator not shown during fetch")
        keepScreenshot(app, named: "AC23 loading")

        XCTAssertTrue(element(app, "todo-title-1").waitForExistence(timeout: 10), "list did not load")
        XCTAssertFalse(loading.exists, "progress indicator still shown after load")

        element(app, "todo-list").firstMatch.swipeDown()
        pause(seconds: 1)
        XCTAssertEqual(server.requestCount("GET", "/todos"), 1, "list must be fetched on launch only")

        keepScreenshot(app, named: "AC23 loaded after pull")
    }

    func testAC24EmptyStateShowsWhenNoTasks() throws {
        let (server, url) = try startServer()
        server.stub("GET", "/todos", .init(status: 200, body: "[]"))

        let app = launchApp(apiBaseURL: url)

        XCTAssertTrue(staticText(app, "Nothing to do. Add your first task.").waitForExistence(timeout: 5),
                      "empty state not shown")
        let rows = app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier BEGINSWITH 'todo-title-'"))
        XCTAssertEqual(rows.count, 0, "no rows expected for an empty list")

        keepScreenshot(app, named: "AC24 empty state")
    }

    func testAC32ServerDownAtLaunchShowsMessageWithoutRetry() throws {
        continueAfterFailure = false
        let app = launchApp(apiBaseURL: try StubServer.closedPortURL())

        XCTAssertTrue(staticText(app, "Can't reach the server").waitForExistence(timeout: 15),
                      "server-down message not shown")
        XCTAssertFalse(element(app, "todo-list").exists, "list must not show when the server is down")
        XCTAssertEqual(app.buttons.count, 0, "no retry or other control expected")

        keepScreenshot(app, named: "AC32 server down at launch")
    }

    // MARK: - Helpers

    private func startServer() throws -> (StubServer, URL) {
        continueAfterFailure = false
        let server = StubServer()
        let url = try server.start()
        addTeardownBlock { server.stop() }
        return (server, url)
    }

    private func element(_ app: XCUIApplication, _ identifier: String) -> XCUIElement {
        app.descendants(matching: .any)[identifier]
    }

    private func staticText(_ app: XCUIApplication, _ label: String) -> XCUIElement {
        app.staticTexts.matching(NSPredicate(format: "label == %@", label)).firstMatch
    }

    private func pause(seconds: TimeInterval) {
        _ = XCTWaiter.wait(for: [XCTestExpectation(description: "pause")], timeout: seconds)
    }
}
