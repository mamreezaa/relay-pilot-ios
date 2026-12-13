import XCTest

@MainActor
final class SearchUITests: XCTestCase {
    private static let twoOpen = #"[{"id":1,"title":"Buy milk","done":false},{"id":2,"title":"Call mom","done":false}]"#
    private static let mixed = #"[{"id":1,"title":"Buy milk","done":false},{"id":2,"title":"Call mom","done":true}]"#
    private static let doneMilk = #"[{"id":1,"title":"Buy milk","done":true},{"id":2,"title":"Call mom","done":false}]"#

    private func launchLoaded(_ body: String) throws -> XCUIApplication {
        let (server, url) = try startServer()
        server.stub("GET", "/todos", .init(status: 200, body: body))
        return launchApp(apiBaseURL: url)
    }

    private func typeQuery(_ app: XCUIApplication, _ text: String) {
        let field = element(app, "search-field")
        XCTAssertTrue(field.waitForExistence(timeout: 10), "search field missing")
        field.tap()
        field.typeText(text)
    }

    func testAC41SearchFieldSitsBetweenAddRowAndListAndAddsNoButton() throws {
        let (server, url) = try startServer()
        server.stub("GET", "/todos", .init(status: 200, body: Self.mixed))
        let app = launchApp(apiBaseURL: url)
        let search = element(app, "search-field")
        XCTAssertTrue(search.waitForExistence(timeout: 10))
        XCTAssertEqual(search.value as? String, "Search tasks")
        XCTAssertTrue(element(app, "todo-list").waitForExistence(timeout: 5))
        XCTAssertGreaterThan(search.frame.minY, element(app, "new-task-field").frame.maxY)
        XCTAssertLessThanOrEqual(search.frame.maxY, element(app, "todo-list").frame.minY)
        XCTAssertEqual(app.buttons.count, 1)
        keepScreenshot(app, named: "AC41 search field placement")
    }

    func testAC42MilkAndUppercaseMilkShowOnlyBuyMilk() throws {
        let (server, url) = try startServer()
        server.stub("GET", "/todos", .init(status: 200, body: Self.twoOpen))
        let app = launchApp(apiBaseURL: url)
        typeQuery(app, "milk")
        XCTAssertEqual(element(app, "search-field").value as? String, "milk")
        XCTAssertTrue(element(app, "todo-title-1").exists)
        XCTAssertTrue(element(app, "todo-title-2").waitForNonExistence(timeout: 5))
        clearText(element(app, "search-field"))
        XCTAssertTrue(element(app, "todo-title-2").waitForExistence(timeout: 5))
        element(app, "search-field").typeText("MILK")
        XCTAssertEqual(element(app, "search-field").value as? String, "MILK")
        XCTAssertTrue(element(app, "todo-title-2").waitForNonExistence(timeout: 5))
        XCTAssertTrue(element(app, "todo-title-1").exists)
        keepScreenshot(app, named: "AC42 milk and MILK")
    }

    func testAC43OuterSpacesTrimmedInnerSpacesKept() throws {
        let (server, url) = try startServer()
        server.stub("GET", "/todos", .init(status: 200, body: Self.twoOpen))
        let app = launchApp(apiBaseURL: url)
        typeQuery(app, "  milk  ")
        XCTAssertTrue(element(app, "todo-title-2").waitForNonExistence(timeout: 5))
        XCTAssertTrue(element(app, "todo-title-1").exists)
        clearText(element(app, "search-field"))
        XCTAssertTrue(element(app, "todo-title-2").waitForExistence(timeout: 5))
        element(app, "search-field").typeText("buy  milk")
        XCTAssertEqual(element(app, "search-field").value as? String, "buy  milk")
        XCTAssertTrue(element(app, "no-match").waitForExistence(timeout: 5))
        keepScreenshot(app, named: "AC43 trimmed outer, kept inner spaces")
    }

    func testAC45DoneTaskIsSearchedAndKeepsDoneLook() throws {
        let (server, url) = try startServer()
        server.stub("GET", "/todos", .init(status: 200, body: Self.doneMilk))
        let app = launchApp(apiBaseURL: url)
        typeQuery(app, "milk")
        XCTAssertTrue(element(app, "todo-title-2").waitForNonExistence(timeout: 5))
        XCTAssertTrue(element(app, "todo-title-1").exists)
        XCTAssertEqual(element(app, "todo-icon-1").value as? String, "checkmark.circle.fill")
        keepScreenshot(app, named: "AC45 done task found")
    }

    func testAC48NoMatchReplacesList() throws {
        let (server, url) = try startServer()
        server.stub("GET", "/todos", .init(status: 200, body: Self.mixed))
        let app = launchApp(apiBaseURL: url)
        typeQuery(app, "xyz")
        XCTAssertEqual(element(app, "search-field").value as? String, "xyz")
        XCTAssertTrue(staticText(app, "No tasks match your search.").waitForExistence(timeout: 5))
        XCTAssertTrue(element(app, "no-match").exists)
        XCTAssertTrue(element(app, "todo-list").waitForNonExistence(timeout: 5))
        keepScreenshot(app, named: "AC48 no match")
    }

    func testAC49ClearingTheFieldShowsFullList() throws {
        let (server, url) = try startServer()
        server.stub("GET", "/todos", .init(status: 200, body: Self.mixed))
        let app = launchApp(apiBaseURL: url)
        typeQuery(app, "milk")
        XCTAssertTrue(element(app, "todo-title-2").waitForNonExistence(timeout: 5))
        XCTAssertTrue(element(app, "todo-title-1").exists)
        clearText(element(app, "search-field"))
        XCTAssertTrue(element(app, "todo-title-1").waitForExistence(timeout: 5))
        XCTAssertTrue(element(app, "todo-title-2").waitForExistence(timeout: 5))
        keepScreenshot(app, named: "AC49 cleared shows full list")
    }

    func testAC50WhitespaceOnlyQueryShowsFullList() throws {
        let (server, url) = try startServer()
        server.stub("GET", "/todos", .init(status: 200, body: Self.mixed))
        let app = launchApp(apiBaseURL: url)
        typeQuery(app, "   ")
        XCTAssertTrue(element(app, "todo-title-1").waitForExistence(timeout: 5))
        XCTAssertTrue(element(app, "todo-title-2").exists)
        XCTAssertFalse(element(app, "no-match").exists)
        keepScreenshot(app, named: "AC50 whitespace shows full list")
    }

    func testAC51EmptyStateWinsOverNoMatch() throws {
        let (server, url) = try startServer()
        server.stub("GET", "/todos", .init(status: 200, body: "[]"))
        let app = launchApp(apiBaseURL: url)
        typeQuery(app, "milk")
        XCTAssertTrue(staticText(app, "Nothing to do. Add your first task.").waitForExistence(timeout: 5))
        XCTAssertFalse(element(app, "no-match").exists)
        keepScreenshot(app, named: "AC51 empty state wins")
    }

    func testAC58NoSearchFieldWhenServerDown() throws {
        let app = launchApp(apiBaseURL: try StubServer.closedPortURL())
        XCTAssertTrue(staticText(app, "Can't reach the server").waitForExistence(timeout: 10))
        XCTAssertFalse(element(app, "search-field").exists)

        let (server, url) = try startServer()
        server.stub("GET", "/todos", .init(status: 200, body: Self.mixed, delay: 3))
        let slow = launchApp(apiBaseURL: url)
        XCTAssertTrue(element(slow, "loading").waitForExistence(timeout: 5))
        XCTAssertFalse(element(slow, "search-field").exists)
        keepScreenshot(slow, named: "AC58 no search field while loading or down")
    }

    func testAC59NoOutOfScopeSearchControls() throws {
        let (server, url) = try startServer()
        server.stub("GET", "/todos", .init(status: 200, body: Self.mixed))
        let app = launchApp(apiBaseURL: url)
        typeQuery(app, "milk")
        dismissKeyboard(app)
        XCTAssertEqual(app.keyboards.count, 0)
        XCTAssertEqual(app.buttons.count, 1)
        XCTAssertTrue(element(app, "add-button").exists)
        keepScreenshot(app, named: "AC59 no extra controls")
    }
}
