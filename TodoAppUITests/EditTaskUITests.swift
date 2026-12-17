import XCTest

@MainActor
final class EditTaskUITests: XCTestCase {
    private static let groceries = #"[{"id":1,"name":"Groceries"}]"#
    private static let milk = #"[{"id":1,"title":"Buy milk","done":false}]"#
    private static let milkInGroceries = #"[{"id":1,"title":"Buy milk","done":false,"groupId":1}]"#

    func testAC111SaveAndReturnSaveTheTrimmedText() throws {
        let (server, url) = try startServer()
        server.stub("PATCH", "/todos/1", .init(status: 200, body: #"{"id":1,"title":"Oat milk","done":false}"#))
        let app = launchLoaded(server, url, groups: "[]", todos: Self.milk)

        let field = openEdit(app, "Edit Buy milk")
        replaceEditText(app, with: "  Oat milk  ")
        XCTAssertEqual(field.value as? String, "  Oat milk  ")
        app.buttons["edit-save"].tap()
        assertEditClosed(app, showing: "Oat milk")
        keepScreenshot(app, named: "AC111 saved with Save")

        server.stub("PATCH", "/todos/1", .init(status: 200, body: #"{"id":1,"title":"Soy milk","done":false}"#))
        _ = openEdit(app, "Edit Oat milk")
        replaceEditText(app, with: "Soy milk")
        app.typeText("\n")
        assertEditClosed(app, showing: "Soy milk")
        XCTAssertEqual(requestBodies(server, "PATCH", "/todos/1"), [#"{"title":"Oat milk"}"#, #"{"title":"Soy milk"}"#])
        XCTAssertEqual(patchCount(server), 2)
        keepScreenshot(app, named: "qa-AC111")
    }

    func testAC112CancelBringsBackTheOldText() throws {
        let (server, url) = try startServer()
        let app = launchLoaded(server, url, groups: "[]", todos: Self.milk)

        let field = openEdit(app, "Edit Buy milk")
        replaceEditText(app, with: "Oat milk")
        XCTAssertEqual(field.value as? String, "Oat milk")
        app.buttons["edit-cancel"].tap()
        assertEditClosed(app, showing: "Buy milk")
        XCTAssertFalse(staticText(app, "Oat milk").exists)
        XCTAssertEqual(patchCount(server), 0)
        keepScreenshot(app, named: "qa-AC112")
    }

    func testAC113StartingAnotherEditDropsTheFirst() throws {
        let (server, url) = try startServer()
        let app = launchLoaded(server, url, groups: #"[{"id":1,"name":"Groceries"},{"id":2,"name":"Work"}]"#,
                               todos: Self.milkInGroceries)

        let field = openEdit(app, "Edit Buy milk")
        replaceEditText(app, with: "Oat milk")
        XCTAssertEqual(field.value as? String, "Oat milk")

        XCTAssertTrue(waitForValue(openEdit(app, "Rename Work"), "Work"), "the edit field must hold 'Work'")
        XCTAssertEqual(app.textFields.matching(identifier: "edit-field").count, 1)
        XCTAssertTrue(staticText(app, "Buy milk").exists, "the first edit must be gone")
        XCTAssertFalse(staticText(app, "Oat milk").exists)
        XCTAssertEqual(patchCount(server), 0)
        keepScreenshot(app, named: "qa-AC113")
    }

    func testAC114OpenEditSurvivesOtherActions() throws {
        let (server, url) = try startServer()
        server.stub("POST", "/todos", .init(status: 201, body: #"{"id":2,"title":"Call dad","done":false}"#))
        server.stub("POST", "/groups", .init(status: 201, body: #"{"id":1,"name":"Home"}"#))
        let app = launchLoaded(server, url, groups: "[]", todos: Self.milk)

        let field = openEdit(app, "Edit Buy milk")
        replaceEditText(app, with: "Oat milk")

        type(app, "Call dad", into: "new-task-field")
        app.buttons["add-button"].tap()
        XCTAssertTrue(staticText(app, "Call dad").waitForExistence(timeout: 10), "task not added")
        XCTAssertEqual(field.value as? String, "Oat milk", "after adding a task")

        type(app, "Home", into: "new-group-field")
        app.buttons["create-group-button"].tap()
        XCTAssertTrue(heading(app, 1).waitForExistence(timeout: 10), "group not created")
        XCTAssertEqual(field.value as? String, "Oat milk", "after creating a group")

        // The left margin, beside the rows.
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.02, dy: 0.5)).tap()
        pause(seconds: 1)
        XCTAssertTrue(field.exists, "tapping an empty part must not end the edit")
        XCTAssertEqual(field.value as? String, "Oat milk", "after tapping an empty part")

        type(app, "boss", into: "search-field")
        XCTAssertTrue(field.waitForNonExistence(timeout: 5), "the search must hide the edited task")
        let search = app.textFields["search-field"]
        search.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: "boss".count))
        XCTAssertTrue(field.waitForExistence(timeout: 5), "the edit must come back")
        pause(seconds: 2) // time to take the focus, if it wrongly did; the keyboard is back too
        XCTAssertEqual(field.value as? String, "Oat milk", "after clearing the search")
        keepScreenshot(app, named: "qa-AC114")

        // No tap first: the search field still has the focus. 'buy' matches only the saved title.
        app.typeText("buy")
        XCTAssertEqual(search.value as? String, "buy", "typing must still go to the search field")
        XCTAssertEqual(field.value as? String, "Oat milk")
        app.buttons["edit-cancel"].tap()
        assertEditClosed(app, showing: "Buy milk")
        XCTAssertEqual(patchCount(server), 0)
    }

    func testAC115EmptyTextCannotBeSaved() throws {
        let (server, url) = try startServer()
        let app = launchLoaded(server, url, groups: "[]", todos: Self.milk)

        let field = openEdit(app, "Edit Buy milk")
        let save = app.buttons["edit-save"]
        XCTAssertTrue(save.isEnabled)
        for text in ["", "   "] {
            replaceEditText(app, with: text)
            XCTAssertEqual(field.value as? String, text)
            XCTAssertFalse(save.isEnabled, "Save must be disabled for '\(text)'")
            app.typeText("\n")
            pause(seconds: 1)
            XCTAssertTrue(field.exists, "Return must leave the field open for '\(text)'")
            XCTAssertEqual(field.value as? String, text)
            XCTAssertFalse(element(app, "edit-error").exists, "no message for '\(text)'")
        }
        XCTAssertEqual(patchCount(server), 0)
        keepScreenshot(app, named: "qa-AC115")
    }

    func testAC117LongTitleIsSentAndTheAPIMessageShows() throws {
        let longTitle = String(repeating: "a", count: 201)
        let (server, url) = try startServer()
        server.stub("PATCH", "/todos/1", .init(status: 400, body: #"{"error":"title must be 1-200 characters"}"#))
        let app = launchLoaded(server, url, groups: "[]", todos: Self.milk)

        let field = openEdit(app, "Edit Buy milk")
        replaceEditText(app, with: longTitle)
        app.buttons["edit-save"].tap()
        let message = element(app, "edit-error")
        XCTAssertTrue(message.waitForExistence(timeout: 10), "no message")
        XCTAssertEqual(message.label, "title must be 1-200 characters")
        XCTAssertGreaterThanOrEqual(message.frame.minY, field.frame.maxY, "the message must be under the field")
        XCTAssertEqual(field.value as? String, longTitle)
        XCTAssertEqual(requestBodies(server, "PATCH", "/todos/1"), [#"{"title":"\#(longTitle)"}"#])
        XCTAssertEqual(patchCount(server), 1)
        keepScreenshot(app, named: "qa-AC117")
    }

    func testAC122EditKeepsPlaceGroupAndDoneState() throws {
        let (server, url) = try startServer()
        server.stub("PATCH", "/todos/2", .init(
            status: 200, body: #"{"id":2,"title":"Oat milk","done":false,"groupId":1}"#))
        server.stub("PATCH", "/todos/3", .init(
            status: 200, body: #"{"id":3,"title":"Brown eggs","done":true,"groupId":1}"#))
        let app = launchLoaded(server, url, groups: Self.groceries, todos: #"""
            [{"id":1,"title":"Buy bread","done":false,"groupId":1},
             {"id":2,"title":"Buy milk","done":false,"groupId":1},
             {"id":3,"title":"Eggs","done":true,"groupId":1}]
            """#)
        XCTAssertEqual(textsTopToBottom(app), ["Groceries", "Buy bread", "Buy milk", "Eggs"])

        // After each edit: two wrong moves in a row can give the right order again.
        for (old, new, expected) in [
            ("Buy milk", "Oat milk", ["Groceries", "Buy bread", "Oat milk", "Eggs"]),
            ("Eggs", "Brown eggs", ["Groceries", "Buy bread", "Oat milk", "Brown eggs"]),
        ] {
            _ = openEdit(app, "Edit \(old)")
            replaceEditText(app, with: new)
            app.buttons["edit-save"].tap()
            assertEditClosed(app, showing: new)
            XCTAssertEqual(textsTopToBottom(app), expected)
        }
        // The line through a done title has no accessibility value; it hangs on the same state as the icon.
        XCTAssertEqual([1, 2, 3].map { element(app, "todo-icon-\($0)").value as? String },
                       ["circle", "circle", "checkmark.circle.fill"])
        keepScreenshot(app, named: "qa-AC122")
    }

    func testAC124SearchUsesTheNewTitleAtOnce() throws {
        let (server, url) = try startServer()
        server.stub("PATCH", "/todos/1", .init(status: 200, body: #"{"id":1,"title":"Buy rice","done":false}"#))
        let app = launchLoaded(server, url, groups: "[]", todos:
            #"[{"id":1,"title":"Buy milk","done":false},{"id":2,"title":"Call mom","done":false}]"#)

        type(app, "milk", into: "search-field")
        XCTAssertTrue(element(app, "todo-title-2").waitForNonExistence(timeout: 5))
        _ = openEdit(app, "Edit Buy milk")
        replaceEditText(app, with: "Buy rice")
        app.buttons["edit-save"].tap()
        let noMatch = element(app, "no-match")
        XCTAssertTrue(noMatch.waitForExistence(timeout: 10), "'Buy rice' must not match 'milk'")
        XCTAssertEqual(noMatch.label, "No tasks match your search.")
        keepScreenshot(app, named: "AC124 no match for the old title")

        clearText(app.textFields["search-field"])
        app.typeText("rice")
        XCTAssertTrue(waitForValue(app.textFields["search-field"], "rice"))
        XCTAssertTrue(element(app, "todo-title-2").waitForNonExistence(timeout: 5))
        XCTAssertEqual(todoTitleRows(app).allElementsBoundByIndex.map(\.label), ["Buy rice"])
        keepScreenshot(app, named: "qa-AC124")
    }

    func testAC141NewTitleShowsOnlyAfterTheServerAnswers() throws {
        // Spec example uses 5 s; 10 s leaves room for the three taps and the checks.
        let delay: TimeInterval = 10
        let (server, url) = try startServer()
        server.stub("PATCH", "/todos/1", .init(
            status: 200, body: #"{"id":1,"title":"Oat milk","done":false,"groupId":1}"#, delay: delay))
        server.stub("PATCH", "/groups/1", .init(status: 200, body: #"{"id":1,"name":"Food"}"#))
        let app = launchLoaded(server, url, groups: Self.groceries, todos: Self.milkInGroceries)

        _ = openEdit(app, "Edit Buy milk")
        replaceEditText(app, with: "Oat milk")
        let firstTap = Date()
        for _ in 1...3 { app.buttons["edit-save"].tap() }
        XCTAssertFalse(staticText(app, "Oat milk").exists, "the new title must wait for the answer")
        XCTAssertTrue(element(app, "edit-field").exists, "the field must stay open during the wait")
        keepScreenshot(app, named: "AC141 waiting for the answer")
        XCTAssertLessThan(Date().timeIntervalSince(firstTap), delay, "the answer came before the checks ended")

        assertEditClosed(app, showing: "Oat milk", timeout: delay + 5)
        pause(seconds: 1) // a second request would be sent by now
        XCTAssertEqual(requestBodies(server, "PATCH", "/todos/1"), [#"{"title":"Oat milk"}"#])
        XCTAssertEqual(patchCount(server), 1)
        keepScreenshot(app, named: "qa-AC141")

        _ = openEdit(app, "Rename Groceries")
        replaceEditText(app, with: "Food")
        app.buttons["edit-save"].tap()
        assertEditClosed(app, showing: "Food")
        XCTAssertEqual(requestBodies(server, "PATCH", "/groups/1"), [#"{"name":"Food"}"#])
        XCTAssertEqual(patchCount(server), 2)
    }

    func testAC145NotFoundReplacesTheWholeScreen() throws {
        let (server, url) = try startServer()
        server.stub("PATCH", "/todos/1", .init(status: 404, body: #"{"error":"not found"}"#))
        let app = launchLoaded(server, url, groups: Self.groceries, todos: Self.milkInGroceries)

        _ = openEdit(app, "Edit Buy milk")
        replaceEditText(app, with: "Oat milk")
        app.buttons["edit-save"].tap()
        let serverDown = element(app, "server-down")
        XCTAssertTrue(serverDown.waitForExistence(timeout: 10), "server-down missing")
        XCTAssertEqual(serverDown.label, "Can't reach the server")
        // The keyboard has buttons of its own.
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 5), "the keyboard must go")
        XCTAssertFalse(element(app, "todo-list").exists)
        XCTAssertEqual(app.textFields.count, 0)
        XCTAssertEqual(app.buttons.count, 0)
        XCTAssertEqual(app.staticTexts.allElementsBoundByIndex.map(\.label), ["Can't reach the server"])
        XCTAssertEqual(requestBodies(server, "PATCH", "/todos/1"), [#"{"title":"Oat milk"}"#])
        keepScreenshot(app, named: "qa-AC145")
    }

    func testAC146UnchangedTextSendsNothing() throws {
        let (server, url) = try startServer()
        let app = launchLoaded(server, url, groups: Self.groceries, todos: Self.milkInGroceries)

        for (pencil, text) in [("Edit Buy milk", "Buy milk"), ("Rename Groceries", "Groceries")] {
            let field = openEdit(app, pencil)
            replaceEditText(app, with: "\(text) ")
            XCTAssertEqual(field.value as? String, "\(text) ")
            app.buttons["edit-save"].tap()
            assertEditClosed(app, showing: text)
        }
        pause(seconds: 1) // a request would have arrived by now
        XCTAssertEqual(patchCount(server), 0)
        keepScreenshot(app, named: "qa-AC146")
    }

    // MARK: - Helpers

    private func launchLoaded(_ server: StubServer, _ url: URL, groups: String, todos: String) -> XCUIApplication {
        server.stub("GET", "/groups", .init(status: 200, body: groups))
        server.stub("GET", "/todos", .init(status: 200, body: todos))
        let app = launchApp(apiBaseURL: url, softwareKeyboard: true)
        XCTAssertTrue(todoTitleRows(app).firstMatch.waitForExistence(timeout: 10), "list did not load")
        return app
    }

    /// No edit field is open, and `text` shows as a title or a heading.
    private func assertEditClosed(_ app: XCUIApplication, showing text: String, timeout: TimeInterval = 10) {
        XCTAssertTrue(element(app, "edit-field").waitForNonExistence(timeout: timeout), "the field is still open")
        XCTAssertTrue(staticText(app, text).waitForExistence(timeout: 5), "'\(text)' does not show")
    }

    private func type(_ app: XCUIApplication, _ text: String, into identifier: String) {
        let field = app.textFields[identifier]
        field.tap()
        field.typeText(text)
        XCTAssertEqual(field.value as? String, text)
    }

    private func waitForValue(_ element: XCUIElement, _ expected: String) -> Bool {
        let exp = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", expected), object: element)
        return XCTWaiter().wait(for: [exp], timeout: 5) == .completed
    }

    /// The group headings and task titles in the order they show.
    private func textsTopToBottom(_ app: XCUIApplication) -> [String] {
        app.staticTexts
            .matching(NSPredicate(format: "identifier BEGINSWITH 'todo-title-' OR identifier BEGINSWITH 'group-heading-'"))
            .allElementsBoundByIndex
            .sorted { $0.frame.minY < $1.frame.minY }
            .map(\.label)
    }
}
