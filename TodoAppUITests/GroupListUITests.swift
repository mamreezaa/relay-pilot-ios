import XCTest

@MainActor
final class GroupListUITests: XCTestCase {
    private static let groceriesAndWork = #"[{"id":1,"name":"Groceries"},{"id":2,"name":"Work"}]"#
    private static let onlyWork = #"[{"id":2,"name":"Work"}]"#
    private static let milkAndBoss =
        #"[{"id":1,"title":"Buy milk","done":false,"groupId":1},{"id":2,"title":"Email boss","done":false,"groupId":2}]"#

    private func heading(_ app: XCUIApplication, _ groupId: Int) -> XCUIElement {
        element(app, "group-heading-\(groupId)").firstMatch
    }

    private func title(_ app: XCUIApplication, _ todoId: Int) -> XCUIElement {
        element(app, "todo-title-\(todoId)").firstMatch
    }

    private func headingIds(_ app: XCUIApplication) -> Set<String> {
        let nodes = app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier BEGINSWITH 'group-heading-'"))
            .allElementsBoundByIndex
        return Set(nodes.map(\.identifier))
    }

    private func typeQuery(_ app: XCUIApplication, _ text: String) {
        let field = element(app, "search-field")
        XCTAssertTrue(field.waitForExistence(timeout: 10), "search field missing")
        field.tap()
        field.typeText(text)
    }

    func testAC70UngroupedTasksComeFirstThenGroupsOldestFirst() throws {
        let (server, url) = try startServer()
        server.stub("GET", "/groups", .init(status: 200, body: #"[{"id":1,"name":"groceries"},{"id":2,"name":"Work"}]"#))
        server.stub("GET", "/todos", .init(status: 200, body:
            #"[{"id":1,"title":"Buy milk","done":false,"groupId":1},{"id":2,"title":"Call mom","done":false,"groupId":null}]"#))
        let app = launchApp(apiBaseURL: url)

        XCTAssertTrue(title(app, 1).waitForExistence(timeout: 10), "list did not load")
        XCTAssertEqual(heading(app, 1).label, "groceries")
        XCTAssertEqual(heading(app, 2).label, "Work")
        XCTAssertEqual(headingIds(app).count, 2)
        let order = [title(app, 2), heading(app, 1), title(app, 1), heading(app, 2)].map(\.frame.minY)
        XCTAssertEqual(order, order.sorted(), "wrong order")
        XCTAssertEqual(Set(order).count, 4)
        XCTAssertEqual(app.buttons.count, 3)
        keepScreenshot(app, named: "AC70 ungrouped first then groups")
    }

    func testAC71TaskWithUnknownGroupShowsAboveTheGroups() throws {
        let (server, url) = try startServer()
        server.stub("GET", "/groups", .init(status: 200, body: #"[{"id":1,"name":"Groceries"}]"#))
        server.stub("GET", "/todos", .init(status: 200, body:
            #"[{"id":1,"title":"Buy milk","done":false,"groupId":9}]"#))
        let app = launchApp(apiBaseURL: url)

        XCTAssertTrue(title(app, 1).waitForExistence(timeout: 10), "list did not load")
        XCTAssertTrue(heading(app, 1).exists)
        XCTAssertLessThan(title(app, 1).frame.minY, heading(app, 1).frame.minY)
        keepScreenshot(app, named: "AC71 unknown group above groups")
    }

    func testAC73TappingTaskInGroupCompletesItInPlace() throws {
        let (server, url) = try startServer()
        server.stub("GET", "/groups", .init(status: 200, body: Self.groceriesAndWork))
        server.stub("GET", "/todos", .init(status: 200, body:
            #"[{"id":1,"title":"Buy milk","done":false,"groupId":1},{"id":3,"title":"Buy bread","done":false,"groupId":1}]"#))
        server.stub("POST", "/todos/1/complete", .init(status: 200, body:
            #"{"id":1,"title":"Buy milk","done":true,"groupId":1}"#))
        let app = launchApp(apiBaseURL: url)

        XCTAssertTrue(title(app, 1).waitForExistence(timeout: 10), "list did not load")
        title(app, 1).tap()
        let icon = element(app, "todo-icon-1")
        let done = NSPredicate(format: "value == 'checkmark.circle.fill'")
        expectation(for: done, evaluatedWith: icon)
        waitForExpectations(timeout: 5)

        let order = [heading(app, 1), title(app, 1), title(app, 3), heading(app, 2)].map(\.frame.minY)
        XCTAssertEqual(order, order.sorted(), "task moved")
        XCTAssertEqual(Set(order).count, 4)
        XCTAssertEqual(server.requestCount("POST", "/todos/1/complete"), 1)
        keepScreenshot(app, named: "AC73 completed in place")
    }

    func testAC74EmptyGroupShowsTextUnderItsHeading() throws {
        let (server, url) = try startServer()
        server.stub("GET", "/groups", .init(status: 200, body: Self.onlyWork))
        server.stub("GET", "/todos", .init(status: 200, body: "[]"))
        let app = launchApp(apiBaseURL: url)

        let text = staticText(app, "No tasks in this group.")
        XCTAssertTrue(text.waitForExistence(timeout: 10), "empty-group text missing")
        XCTAssertGreaterThan(text.frame.minY, heading(app, 2).frame.minY)
        XCTAssertTrue(element(app, "group-empty-2").firstMatch.exists)
        keepScreenshot(app, named: "AC74 empty group text")
    }

    func testAC75EmptyStateShowsOnlyWithoutTasksAndGroups() throws {
        let (server, url) = try startServer()
        server.stub("GET", "/todos", .init(status: 200, body: "[]"))
        var app = launchApp(apiBaseURL: url)

        XCTAssertTrue(element(app, "empty-state").waitForExistence(timeout: 10), "empty state missing")
        typeQuery(app, "milk")
        XCTAssertTrue(element(app, "empty-state").exists, "empty state hidden by query")
        XCTAssertFalse(element(app, "no-match").exists, "no-match shown instead of empty state")
        app.terminate()

        server.stub("GET", "/groups", .init(status: 200, body: Self.onlyWork))
        app = launchApp(apiBaseURL: url)
        XCTAssertTrue(staticText(app, "No tasks in this group.").waitForExistence(timeout: 10))
        XCTAssertTrue(heading(app, 2).exists)
        XCTAssertFalse(element(app, "empty-state").exists)
        keepScreenshot(app, named: "AC75 group without tasks")
    }

    func testAC76SearchShowsOnlyGroupsWithAMatch() throws {
        let (server, url) = try startServer()
        server.stub("GET", "/groups", .init(status: 200, body: Self.groceriesAndWork))
        server.stub("GET", "/todos", .init(status: 200, body: Self.milkAndBoss))
        let app = launchApp(apiBaseURL: url)

        typeQuery(app, "milk")
        XCTAssertTrue(heading(app, 1).waitForExistence(timeout: 5))
        XCTAssertTrue(title(app, 1).exists)
        XCTAssertTrue(heading(app, 2).waitForNonExistence(timeout: 5), "Work heading still shown")
        XCTAssertTrue(title(app, 2).waitForNonExistence(timeout: 5), "Email boss still shown")
        keepScreenshot(app, named: "AC76 search hides groups without match")
    }

    func testAC77NoMatchShowsNoGroupHeading() throws {
        let (server, url) = try startServer()
        server.stub("GET", "/groups", .init(status: 200, body: Self.groceriesAndWork))
        server.stub("GET", "/todos", .init(status: 200, body: Self.milkAndBoss))
        var app = launchApp(apiBaseURL: url)

        typeQuery(app, "xyz")
        XCTAssertTrue(staticText(app, "No tasks match your search.").waitForExistence(timeout: 5))
        XCTAssertEqual(headingIds(app).count, 0)
        XCTAssertFalse(element(app, "todo-list").exists)
        app.terminate()

        server.stub("GET", "/groups", .init(status: 200, body: Self.onlyWork))
        server.stub("GET", "/todos", .init(status: 200, body: "[]"))
        app = launchApp(apiBaseURL: url)
        typeQuery(app, "milk")
        XCTAssertTrue(staticText(app, "No tasks match your search.").waitForExistence(timeout: 5))
        XCTAssertEqual(headingIds(app).count, 0)
        XCTAssertFalse(element(app, "todo-list").exists)
        keepScreenshot(app, named: "AC77 no match without headings")
    }

    func testAC78GroupNamesAreNotSearchedAndSpacesShowEverything() throws {
        let (server, url) = try startServer()
        server.stub("GET", "/groups", .init(status: 200, body: Self.groceriesAndWork))
        server.stub("GET", "/todos", .init(status: 200, body:
            #"[{"id":1,"title":"Buy milk","done":false,"groupId":1}]"#))
        let app = launchApp(apiBaseURL: url)

        typeQuery(app, "groceries")
        XCTAssertTrue(staticText(app, "No tasks match your search.").waitForExistence(timeout: 5))
        clearText(element(app, "search-field"))
        element(app, "search-field").typeText("   ")
        XCTAssertTrue(heading(app, 1).waitForExistence(timeout: 5))
        XCTAssertTrue(heading(app, 2).exists)
        XCTAssertTrue(title(app, 1).exists)
        XCTAssertTrue(staticText(app, "No tasks in this group.").exists)
        keepScreenshot(app, named: "AC78 names not searched, spaces show all")
    }
}
