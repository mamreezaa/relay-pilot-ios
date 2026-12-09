import XCTest

@MainActor
final class ServerFailureUITests: XCTestCase {
    private static let oneTodo = #"[{"id":1,"title":"Call mom","done":false}]"#

    private func assertServerDownReplacesScreen(_ app: XCUIApplication) {
        XCTAssertTrue(staticText(app, "Can't reach the server").waitForExistence(timeout: 10),
                      "server-down message did not appear")
        XCTAssertTrue(element(app, "todo-list").waitForNonExistence(timeout: 5), "list still visible")
        XCTAssertTrue(element(app, "new-task-field").waitForNonExistence(timeout: 5), "text field still visible")
        XCTAssertTrue(element(app, "add-button").waitForNonExistence(timeout: 5), "Add button still visible")

        for phrase in ["retry", "try again"] {
            let retry = app.buttons.matching(NSPredicate(format: "label CONTAINS[c] %@", phrase))
            XCTAssertEqual(retry.count, 0, "no retry control expected (\(phrase))")
        }
    }

    func testAC33AddServerErrorReplacesListWithServerDown() throws {
        let (server, url) = try startServer()
        server.stub("GET", "/todos", .init(status: 200, body: Self.oneTodo))
        server.stub("POST", "/todos", .init(status: 500, body: "{}"))

        let app = launchApp(apiBaseURL: url)
        let field = element(app, "new-task-field")
        XCTAssertTrue(field.waitForExistence(timeout: 10), "list did not load")
        field.tap()
        field.typeText("Buy milk")
        element(app, "add-button").tap()

        assertServerDownReplacesScreen(app)

        keepScreenshot(app, named: "AC33 add failed")
    }

    func testAC33CompleteNotFoundReplacesListWithServerDown() throws {
        let (server, url) = try startServer()
        server.stub("GET", "/todos", .init(status: 200, body: Self.oneTodo))

        let app = launchApp(apiBaseURL: url)
        let title1 = element(app, "todo-title-1")
        XCTAssertTrue(title1.waitForExistence(timeout: 10), "list did not load")
        title1.tap()

        assertServerDownReplacesScreen(app)
        XCTAssertEqual(server.requestCount("POST", "/todos/1/complete"), 1)

        keepScreenshot(app, named: "AC33 complete failed")
    }
}
