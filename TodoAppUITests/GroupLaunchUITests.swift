import XCTest

@MainActor
final class GroupLaunchUITests: XCTestCase {
    private static let oneTodo = #"[{"id":1,"title":"Call mom","done":false}]"#

    func testAC94ProgressShowsUntilBothListsLoadAndEachIsRequestedOnce() throws {
        let (server, url) = try startServer()
        server.stub("GET", "/groups", .init(status: 200, body: "[]", delay: 4))
        server.stub("GET", "/todos", .init(status: 200, body: Self.oneTodo))

        let app = launchApp(apiBaseURL: url)

        let loading = element(app, "loading")
        XCTAssertTrue(loading.waitForExistence(timeout: 1.5), "progress indicator not shown")
        XCTAssertFalse(element(app, "todo-list").exists, "list shown before both lists arrived")
        keepScreenshot(app, named: "AC94 loading until both lists arrive")

        XCTAssertTrue(element(app, "todo-title-1").waitForExistence(timeout: 10), "list did not load")
        XCTAssertFalse(loading.exists, "progress indicator still shown after load")
        XCTAssertEqual(server.requestCount("GET", "/todos"), 1)
        XCTAssertEqual(server.requestCount("GET", "/groups"), 1)
        keepScreenshot(app, named: "AC94 loaded after both lists arrive")
    }

    private func assertServerDown(_ app: XCUIApplication) {
        XCTAssertTrue(staticText(app, "Can't reach the server").waitForExistence(timeout: 10),
                      "server-down message did not appear")
        for identifier in ["todo-list", "empty-state", "new-task-field", "search-field"] {
            XCTAssertFalse(element(app, identifier).exists, "\(identifier) still visible")
        }
        XCTAssertEqual(app.buttons.count, 0, "no button expected on the server-down screen")
    }

    func testAC95GroupsFailureShowsServerDown() throws {
        let (server, url) = try startServer()
        server.stub("GET", "/todos", .init(status: 200, body: "[]"))
        server.stub("GET", "/groups", .init(status: 500, body: "{}"))

        let app = launchApp(apiBaseURL: url)

        assertServerDown(app)
        XCTAssertEqual(server.requestCount("GET", "/todos"), 1)
        XCTAssertEqual(server.requestCount("GET", "/groups"), 1)
        keepScreenshot(app, named: "AC95 groups failed")
    }

    func testAC95TodosFailureShowsServerDown() throws {
        let (server, url) = try startServer()
        server.stub("GET", "/todos", .init(status: 500, body: "{}"))
        server.stub("GET", "/groups", .init(status: 200, body: "[]"))

        let app = launchApp(apiBaseURL: url)

        assertServerDown(app)
        XCTAssertEqual(server.requestCount("GET", "/todos"), 1)
        XCTAssertEqual(server.requestCount("GET", "/groups"), 1)
        keepScreenshot(app, named: "AC95 todos failed")
    }
}
