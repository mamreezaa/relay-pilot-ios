import XCTest

@MainActor
final class CreateGroupUITests: XCTestCase {
    private static let onlyGroceries = #"[{"id":1,"name":"Groceries"}]"#
    private static let workCreated = #"{"id":2,"name":"Work"}"#
    private static let lengthError = "Group name must be 1-50 characters"
    private static let duplicateError = "A group with this name already exists"
    private static let emptyGroup = "No tasks in this group."

    func testAC62CreateGroupTrimsAddsBelowAndClearsField() throws {
        let (server, url) = try startServer()
        let app = launchLoaded(server, url, groups: Self.onlyGroceries)
        server.stub("POST", "/groups", .init(status: 201, body: Self.workCreated))

        typeName(app, "  Work  ")
        XCTAssertEqual(fieldText(app), "  Work  ")
        tapCreate(app)

        XCTAssertTrue(heading(app, 2).waitForExistence(timeout: 10), "new group did not appear")
        XCTAssertEqual(headingLabels(app), ["Groceries", "Work"])
        XCTAssertEqual(fieldText(app), "New group", "field was not cleared")
        XCTAssertEqual(postBodies(server), [#"{"name":"Work"}"#])
        keepScreenshot(app, named: "AC62 Work below Groceries")
    }

    func testAC63FiftyOneEmojiAreRejectedAndFiftyAccepted() throws {
        let fifty = String(repeating: "👍", count: 50)
        let (server, url) = try startServer()
        let app = launchLoaded(server, url, groups: "[]")
        server.stub("POST", "/groups", .init(status: 201, body: #"{"id":1,"name":"\#(fifty)"}"#))

        typeName(app, fifty + "👍")
        XCTAssertEqual(fieldText(app), fifty + "👍")
        tapCreate(app)
        assertErrorUnderField(app, Self.lengthError)
        XCTAssertEqual(headingLabels(app), [])
        XCTAssertEqual(server.requestCount("POST", "/groups"), 0)
        keepScreenshot(app, named: "AC63 51 emoji rejected")

        deleteLastCharacter(app)
        XCTAssertEqual(fieldText(app), fifty)
        tapCreate(app)
        XCTAssertTrue(heading(app, 1).waitForExistence(timeout: 10), "50 emoji were not accepted")
        XCTAssertEqual(headingLabels(app), [fifty])
        XCTAssertEqual(postBodies(server), [#"{"name":"\#(fifty)"}"#])
        keepScreenshot(app, named: "AC63 50 emoji accepted")
    }

    func testAC64EmptyOrSpacesDoesNothing() throws {
        let (server, url) = try startServer()
        let app = launchLoaded(server, url, groups: "[]")
        server.stub("POST", "/groups", .init(status: 201, body: Self.workCreated))

        tapCreate(app)
        assertNothingHappened(app, server)
        typeName(app, "   ")
        XCTAssertEqual(fieldText(app), "   ")
        tapCreate(app)
        assertNothingHappened(app, server)
        keepScreenshot(app, named: "AC64 nothing happened")

        // The same button does create once there is a name, so the taps above did land.
        element(app, "new-group-field").typeText("Work")
        tapCreate(app)
        XCTAssertTrue(heading(app, 2).waitForExistence(timeout: 10), "Create group does not work at all")
        XCTAssertEqual(postBodies(server), [#"{"name":"Work"}"#])
        keepScreenshot(app, named: "AC64 a real name is created")
    }

    func testAC65TooLongNameShowsErrorAndEditingHidesIt() throws {
        let (server, url) = try startServer()
        let app = launchLoaded(server, url, groups: "[]")

        let typed = try typeFiftyOneLetters(app)
        XCTAssertFalse(element(app, "group-error").exists, "message shown before Create group")
        tapCreate(app)
        assertErrorUnderField(app, Self.lengthError)
        XCTAssertEqual(fieldText(app), typed, "typed text must be kept")
        XCTAssertEqual(headingLabels(app), [])
        keepScreenshot(app, named: "AC65 length message")

        deleteLastCharacter(app)
        XCTAssertTrue(element(app, "group-error").waitForNonExistence(timeout: 5), "message must hide on edit")
        XCTAssertEqual(fieldText(app), String(typed.dropLast()))
        keepScreenshot(app, named: "AC65 message hidden")
    }

    func testAC66DuplicateNameIsRejectedButAccentsCount() throws {
        let (server, url) = try startServer()
        server.stub("POST", "/groups", .init(status: 201, body: #"{"id":2,"name":"Café"}"#))
        var app = launchLoaded(server, url, groups: Self.onlyGroceries)

        typeName(app, " groceries ")
        // Not capitalised by the keyboard, or this would not prove that case is ignored.
        XCTAssertEqual(fieldText(app), " groceries ")
        tapCreate(app)
        assertErrorUnderField(app, Self.duplicateError)
        XCTAssertEqual(fieldText(app), " groceries ", "typed text must be kept")
        XCTAssertEqual(headingLabels(app), ["Groceries"])
        XCTAssertEqual(server.requestCount("POST", "/groups"), 0)
        keepScreenshot(app, named: "AC66 duplicate rejected")
        app.terminate()

        app = launchLoaded(server, url, groups: #"[{"id":1,"name":"Cafe"}]"#)
        typeName(app, "Café")
        XCTAssertEqual(fieldText(app), "Café")
        tapCreate(app)
        XCTAssertTrue(heading(app, 2).waitForExistence(timeout: 10), "Café was not created")
        XCTAssertEqual(headingLabels(app), ["Cafe", "Café"])
        XCTAssertEqual(postBodies(server), [#"{"name":"Café"}"#])
        keepScreenshot(app, named: "AC66 Café next to Cafe")
    }

    func testAC67LocalChecksSendNoRequest() throws {
        let (server, url) = try startServer()
        let app = launchLoaded(server, url, groups: Self.onlyGroceries)
        server.stub("POST", "/groups", .init(status: 201, body: Self.workCreated))

        typeName(app, "groceries")
        tapCreate(app)
        assertErrorUnderField(app, Self.duplicateError)
        clearText(element(app, "new-group-field"))
        XCTAssertEqual(fieldText(app), "New group", "field not empty")
        _ = try typeFiftyOneLetters(app)
        tapCreate(app)
        assertErrorUnderField(app, Self.lengthError)

        pause(seconds: 1)
        XCTAssertEqual(server.requestCount("POST", "/groups"), 0, "a local check must send nothing")
        XCTAssertEqual(headingLabels(app), ["Groceries"])
        keepScreenshot(app, named: "AC67 no request sent")
    }

    func testAC75CreatingAGroupReplacesTheEmptyState() throws {
        let (server, url) = try startServer()
        let app = launchLoaded(server, url, groups: "[]")
        server.stub("POST", "/groups", .init(status: 201, body: #"{"id":1,"name":"Work"}"#))

        let emptyState = staticText(app, "Nothing to do. Add your first task.")
        XCTAssertTrue(emptyState.waitForExistence(timeout: 5), "empty state missing")
        let search = element(app, "search-field")
        search.tap()
        search.typeText("milk")
        XCTAssertEqual(search.value as? String, "milk")
        XCTAssertTrue(emptyState.exists, "empty state hidden by the query")
        clearText(search)
        XCTAssertEqual(search.value as? String, "Search tasks", "query not cleared")

        typeName(app, "Work")
        tapCreate(app)
        XCTAssertTrue(heading(app, 1).waitForExistence(timeout: 10), "new group did not appear")
        XCTAssertEqual(headingLabels(app), ["Work"])
        let text = staticText(app, Self.emptyGroup)
        XCTAssertTrue(text.waitForExistence(timeout: 5), "empty-group text missing")
        XCTAssertGreaterThan(text.frame.minY, heading(app, 1).frame.minY)
        XCTAssertTrue(emptyState.waitForNonExistence(timeout: 5), "empty state still shown")
        keepScreenshot(app, named: "AC75 Work replaces the empty state")
    }

    func testAC96CreateGroupIsNotOptimisticAndRepeatTapsSendOnePost() throws {
        let (server, url) = try startServer()
        let app = launchLoaded(server, url, groups: "[]")
        server.stub("POST", "/groups", .init(status: 201, body: #"{"id":1,"name":"Groceries"}"#, delay: 5))

        typeName(app, "Groceries")
        let create = app.buttons["create-group-button"]
        create.tap()
        create.tap()
        create.tap()
        // Also proves that all three taps landed before the answer.
        XCTAssertEqual(headingLabels(app), [], "group must not appear before the server answers")
        XCTAssertGreaterThanOrEqual(server.requestCount("POST", "/groups"), 1, "nothing was sent")
        keepScreenshot(app, named: "AC96 in flight")

        XCTAssertTrue(heading(app, 1).waitForExistence(timeout: 15), "new group did not appear")
        // Long enough for the answer to a second POST sent by a later tap.
        pause(seconds: 5)
        XCTAssertEqual(headingLabels(app), ["Groceries"])
        XCTAssertEqual(postBodies(server), [#"{"name":"Groceries"}"#])
        keepScreenshot(app, named: "AC96 one group")
    }

    func testAC97ServerRejectionShowsMessageKeepsTextAndEditingHidesIt() throws {
        let (server, url) = try startServer()
        let app = launchLoaded(server, url, groups: "[]")
        server.stub("POST", "/groups", .init(status: 409, body: #"{"error":"group already exists"}"#))

        typeName(app, "Groceries")
        tapCreate(app)
        assertErrorUnderField(app, "group already exists")
        XCTAssertEqual(fieldText(app), "Groceries", "typed text must be kept")
        XCTAssertEqual(headingLabels(app), [])
        XCTAssertEqual(server.requestCount("POST", "/groups"), 1)
        keepScreenshot(app, named: "AC97 server message")

        deleteLastCharacter(app)
        XCTAssertTrue(element(app, "group-error").waitForNonExistence(timeout: 5), "message must hide on edit")
        XCTAssertEqual(fieldText(app), "Grocerie")
        keepScreenshot(app, named: "AC97 message hidden")
    }

    func testAC98OtherFailureReplacesTheWholeScreen() throws {
        let (server, url) = try startServer()
        let app = launchLoaded(server, url, groups: Self.onlyGroceries)
        server.stub("POST", "/groups", .init(status: 500, body: #"{"error":"internal error"}"#))

        typeName(app, "Work")
        tapCreate(app)
        XCTAssertTrue(staticText(app, "Can't reach the server").waitForExistence(timeout: 10),
                      "server-down message did not appear")
        XCTAssertTrue(element(app, "todo-list").waitForNonExistence(timeout: 5), "list still visible")
        // The keyboard has buttons of its own until it is gone.
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 5), "keyboard still visible")
        XCTAssertEqual(app.textFields.count, 0)
        XCTAssertEqual(app.buttons.count, 0)
        XCTAssertEqual(headingLabels(app), [])
        XCTAssertEqual(server.requestCount("POST", "/groups"), 1)
        keepScreenshot(app, named: "AC98 server down")
    }

    // MARK: - Helpers

    /// Launches with no tasks and the given `GET /groups` body, and waits for the loaded screen.
    private func launchLoaded(_ server: StubServer, _ url: URL, groups: String) -> XCUIApplication {
        server.stub("GET", "/groups", .init(status: 200, body: groups))
        server.stub("GET", "/todos", .init(status: 200, body: "[]"))
        let app = launchApp(apiBaseURL: url)
        XCTAssertTrue(element(app, "new-group-field").waitForExistence(timeout: 10), "list did not load")
        return app
    }

    private func typeName(_ app: XCUIApplication, _ text: String) {
        let field = element(app, "new-group-field")
        field.tap()
        field.typeText(text)
    }

    /// Types 51 x 'a' and returns the text as typed: the keyboard may capitalise the first letter.
    private func typeFiftyOneLetters(_ app: XCUIApplication) throws -> String {
        let letters = String(repeating: "a", count: 51)
        typeName(app, letters)
        let typed = try XCTUnwrap(fieldText(app))
        XCTAssertEqual(typed.lowercased(), letters)
        return typed
    }

    /// Deletes before the cursor, which stays at the end because the field keeps its focus.
    private func deleteLastCharacter(_ app: XCUIApplication) {
        element(app, "new-group-field").typeText(XCUIKeyboardKey.delete.rawValue)
    }

    private func tapCreate(_ app: XCUIApplication) {
        app.buttons["create-group-button"].tap()
    }

    /// The field's text, or its placeholder 'New group' when it is empty.
    private func fieldText(_ app: XCUIApplication) -> String? {
        element(app, "new-group-field").value as? String
    }

    private func heading(_ app: XCUIApplication, _ groupId: Int) -> XCUIElement {
        app.staticTexts["group-heading-\(groupId)"].firstMatch
    }

    /// The label of every group heading, top to bottom.
    private func headingLabels(_ app: XCUIApplication) -> [String] {
        app.staticTexts.matching(NSPredicate(format: "identifier BEGINSWITH 'group-heading-'"))
            .allElementsBoundByIndex
            .sorted { $0.frame.minY < $1.frame.minY }
            .map(\.label)
    }

    private func assertErrorUnderField(_ app: XCUIApplication, _ text: String) {
        let error = app.staticTexts["group-error"]
        XCTAssertTrue(error.waitForExistence(timeout: 10), "message not shown")
        XCTAssertEqual(error.label, text)
        XCTAssertGreaterThanOrEqual(error.frame.minY, element(app, "new-group-field").frame.maxY)
        XCTAssertLessThanOrEqual(error.frame.maxY, element(app, "search-field").frame.minY)
    }

    private func assertNothingHappened(_ app: XCUIApplication, _ server: StubServer) {
        pause(seconds: 1)
        XCTAssertEqual(headingLabels(app), [])
        XCTAssertFalse(element(app, "group-error").exists, "no message expected")
        XCTAssertEqual(server.requestCount("POST", "/groups"), 0, "nothing should be sent")
    }

    private func postBodies(_ server: StubServer) -> [String] {
        server.recordedRequests
            .filter { $0.method == "POST" && $0.path == "/groups" }
            .map { String(decoding: $0.body, as: UTF8.self) }
    }
}
