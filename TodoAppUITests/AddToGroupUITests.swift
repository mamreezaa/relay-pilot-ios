import XCTest

@MainActor
final class AddToGroupUITests: XCTestCase {
    private static let onlyGroceries = #"[{"id":1,"name":"Groceries"}]"#
    private static let groceriesAndWork = #"[{"id":1,"name":"Groceries"},{"id":2,"name":"Work"}]"#
    private static let milkAndBoss =
        #"[{"id":1,"title":"Buy milk","done":false,"groupId":1},{"id":2,"title":"Email boss","done":false,"groupId":2}]"#

    func testAC68CreatingGroupsAddsThemToThePickerAndKeepsTheChoice() throws {
        let (server, url) = try startServer()
        let app = launchLoaded(server, url, groups: "[]", todos: "[]")
        XCTAssertEqual(pickerOptions(app), ["No group"])

        server.stub("POST", "/groups", .init(status: 201, body: #"{"id":1,"name":"Groceries"}"#))
        createGroup(app, "Groceries")
        XCTAssertTrue(heading(app, 1).waitForExistence(timeout: 10), "Groceries was not created")
        XCTAssertEqual(pickedGroup(app), "No group", "creating the first group changed the choice")

        server.stub("POST", "/groups", .init(status: 201, body: #"{"id":2,"name":"Work"}"#))
        createGroup(app, "Work")
        XCTAssertTrue(heading(app, 2).waitForExistence(timeout: 10), "Work was not created")
        XCTAssertEqual(pickerOptions(app), ["No group", "Groceries", "Work"])
        XCTAssertEqual(pickedGroup(app), "No group", "creating a group changed the choice")
        keepScreenshot(app, named: "AC68 No group still picked")
    }

    func testAC69TasksGoIntoThePickedGroupAndThePickerKeepsIt() throws {
        let (server, url) = try startServer()
        let app = launchLoaded(server, url, groups: Self.groceriesAndWork, todos: "[]")

        pickGroup(app, "Groceries")
        stubCreatedTask(server, id: 1, title: "Buy milk", groupId: 1)
        addTask(app, "Buy milk")
        XCTAssertTrue(element(app, "todo-title-1").waitForExistence(timeout: 10), "Buy milk did not appear")
        XCTAssertEqual(listLabels(app), ["Groceries", "Buy milk", "Work"])
        XCTAssertEqual(pickedGroup(app), "Groceries", "the first Add changed the choice")

        stubCreatedTask(server, id: 2, title: "Buy eggs", groupId: 1)
        addTask(app, "Buy eggs")
        XCTAssertTrue(element(app, "todo-title-2").waitForExistence(timeout: 10), "Buy eggs did not appear")
        XCTAssertEqual(listLabels(app), ["Groceries", "Buy milk", "Buy eggs", "Work"])
        XCTAssertEqual(pickedGroup(app), "Groceries", "the second Add changed the choice")

        // The stub decides where a task shows, so the requests must name the group too.
        let bodies = postBodies(server, "/todos")
        XCTAssertEqual(bodies.count, 2)
        assertBody(bodies[0], title: "Buy milk", groupId: 1)
        assertBody(bodies[1], title: "Buy eggs", groupId: 1)
        keepScreenshot(app, named: "AC69 both tasks in Groceries")
    }

    func testAC79AddAndCreateDuringASearchKeepTheQuery() throws {
        let (server, url) = try startServer()
        let app = launchLoaded(server, url, groups: Self.groceriesAndWork, todos: Self.milkAndBoss)
        stubCreatedTask(server, id: 3, title: "Call dad", groupId: 1)
        server.stub("POST", "/groups", .init(status: 201, body: #"{"id":3,"name":"Home"}"#))

        let search = element(app, "search-field")
        search.tap()
        search.typeText("milk")
        pickGroup(app, "Groceries")
        addTask(app, "Call dad")
        // Neither result shows during the search; a cleared field tells that the answer has arrived.
        waitForValue(element(app, "new-task-field"), "New task")
        createGroup(app, "Home")
        waitForValue(element(app, "new-group-field"), "New group")

        XCTAssertEqual(search.value as? String, "milk", "query changed")
        XCTAssertEqual(listLabels(app), ["Groceries", "Buy milk"])
        XCTAssertEqual(pickedGroup(app), "Groceries", "creating a group changed the choice")
        let bodies = postBodies(server, "/todos")
        XCTAssertEqual(bodies.count, 1)
        assertBody(bodies[0], title: "Call dad", groupId: 1)
        keepScreenshot(app, named: "AC79 query kept")

        clearText(search)
        XCTAssertEqual(search.value as? String, "Search tasks", "query not cleared")
        dismissKeyboard(app)
        XCTAssertTrue(heading(app, 3).waitForExistence(timeout: 5), "Home missing")
        XCTAssertEqual(listLabels(app), ["Groceries", "Buy milk", "Call dad", "Work", "Email boss", "Home"])
        keepScreenshot(app, named: "AC79 everything after clearing")
    }

    func testAC99RequestCarriesGroupIdOnlyWhenPicked() throws {
        let (server, url) = try startServer()
        let app = launchLoaded(server, url, groups: Self.onlyGroceries, todos: "[]")

        pickGroup(app, "Groceries")
        stubCreatedTask(server, id: 1, title: "Buy milk", groupId: 1)
        addTask(app, "Buy milk")
        XCTAssertTrue(element(app, "todo-title-1").waitForExistence(timeout: 10), "first task did not appear")

        pickGroup(app, "No group")
        stubCreatedTask(server, id: 2, title: "Buy milk", groupId: nil)
        addTask(app, "Buy milk")
        XCTAssertTrue(element(app, "todo-title-2").waitForExistence(timeout: 10), "second task did not appear")

        let bodies = postBodies(server, "/todos")
        XCTAssertEqual(bodies.count, 2)
        assertBody(bodies[0], title: "Buy milk", groupId: 1)
        XCTAssertEqual(bodies[1], #"{"title":"Buy milk"}"#)
        XCTAssertEqual(listLabels(app), ["Buy milk", "Groceries", "Buy milk"])
        keepScreenshot(app, named: "AC99 one task with and one without a group")
    }

    func testAC100GroupNotFoundShowsUnderTheTaskField() throws {
        let (server, url) = try startServer()
        let app = launchLoaded(server, url, groups: Self.onlyGroceries,
                               todos: #"[{"id":1,"title":"Call mom","done":false,"groupId":1}]"#)
        server.stub("POST", "/todos", .init(status: 400, body: #"{"error":"group not found"}"#))

        pickGroup(app, "Groceries")
        addTask(app, "Buy milk")

        let error = app.staticTexts["add-error"]
        XCTAssertTrue(error.waitForExistence(timeout: 10), "message not shown")
        XCTAssertEqual(error.label, "group not found")
        let taskField = element(app, "new-task-field")
        XCTAssertGreaterThanOrEqual(error.frame.minY, taskField.frame.maxY)
        XCTAssertLessThanOrEqual(error.frame.maxY, element(app, "new-group-field").frame.minY)
        XCTAssertEqual(taskField.value as? String, "Buy milk", "typed text must be kept")
        XCTAssertEqual(listLabels(app), ["Groceries", "Call mom"], "list must be unchanged")
        XCTAssertEqual(server.requestCount("POST", "/todos"), 1)
        keepScreenshot(app, named: "AC100 group not found")
    }

    // MARK: - Helpers

    private func launchLoaded(_ server: StubServer, _ url: URL, groups: String, todos: String) -> XCUIApplication {
        server.stub("GET", "/groups", .init(status: 200, body: groups))
        server.stub("GET", "/todos", .init(status: 200, body: todos))
        let app = launchApp(apiBaseURL: url)
        XCTAssertTrue(element(app, "new-task-field").waitForExistence(timeout: 10), "list did not load")
        return app
    }

    private func stubCreatedTask(_ server: StubServer, id: Int, title: String, groupId: Int?) {
        let group = groupId.map(String.init) ?? "null"
        server.stub("POST", "/todos", .init(status: 201, body:
            #"{"id":\#(id),"title":"\#(title)","done":false,"groupId":\#(group)}"#))
    }

    private func addTask(_ app: XCUIApplication, _ title: String) {
        let field = element(app, "new-task-field")
        field.tap()
        field.typeText(title)
        app.buttons["add-button"].tap()
    }

    private func createGroup(_ app: XCUIApplication, _ name: String) {
        let field = element(app, "new-group-field")
        field.tap()
        field.typeText(name)
        app.buttons["create-group-button"].tap()
    }

    private func waitForValue(_ field: XCUIElement, _ value: String) {
        let shown = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", value), object: field)
        XCTAssertEqual(XCTWaiter().wait(for: [shown], timeout: 10), .completed, "field does not show '\(value)'")
    }

    /// The group headings and task titles in the list, top to bottom.
    private func listLabels(_ app: XCUIApplication) -> [String] {
        app.staticTexts
            .matching(NSPredicate(
                format: "identifier BEGINSWITH 'group-heading-' OR identifier BEGINSWITH 'todo-title-'"))
            .allElementsBoundByIndex
            .sorted { $0.frame.minY < $1.frame.minY }
            .map(\.label)
    }

    /// Exactly these two keys; JSON does not fix their order.
    private func assertBody(_ body: String, title: String, groupId: Int) {
        let allowed = [#"{"title":"\#(title)","groupId":\#(groupId)}"#, #"{"groupId":\#(groupId),"title":"\#(title)"}"#]
        XCTAssertTrue(allowed.contains(body), "unexpected body \(body)")
    }
}
