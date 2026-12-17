import XCTest

@MainActor
final class RenameGroupUITests: XCTestCase {
    private static let groceriesAndWork = #"[{"id":1,"name":"Groceries"},{"id":2,"name":"Work"}]"#
    private static let milkInGroceries = #"[{"id":1,"title":"Buy milk","done":false,"groupId":1}]"#
    private static let taken = "A group with this name already exists"

    func testAC118TakenOrLongNameIsRejected() throws {
        let (server, url) = try startServer()
        let app = launchForEditing(server, url, groups: Self.groceriesAndWork, todos: Self.milkInGroceries)

        _ = openEdit(app, "Rename Groceries")
        // Typing hides a message, so each one that shows comes from its own Save.
        for (name, message, picture) in [
            ("Work", Self.taken, "qa-AC118"),
            (" work ", Self.taken, "AC118 taken name in another case with spaces"),
            (String(repeating: "a", count: 51), "Group name must be 1-50 characters", "AC118 long name"),
        ] {
            replaceEditText(app, with: name)
            XCTAssertFalse(element(app, "edit-error").exists, "a message before Save for '\(name)'")
            app.buttons["edit-save"].tap()
            assertMessageUnderField(app, message, text: name)
            pause(seconds: 2) // the test's typing hides the on-screen keyboard for a moment
            keepScreenshot(app, named: picture)
        }
        XCTAssertEqual(patchCount(server), 0)
    }

    func testAC119CaseChangeAndAccentsAreSaved() throws {
        let (server, url) = try startServer()
        server.stub("PATCH", "/groups/1", .init(status: 200, body: #"{"id":1,"name":"Groceries"}"#))
        server.stub("PATCH", "/groups/3", .init(status: 200, body: #"{"id":3,"name":"Café"}"#))
        let app = launchForEditing(
            server, url, groups: #"[{"id":1,"name":"groceries"},{"id":2,"name":"Cafe"},{"id":3,"name":"Work"}]"#,
            todos: Self.milkInGroceries)

        for (old, new) in [("groceries", "Groceries"), ("Work", "Café")] {
            let field = openEdit(app, "Rename \(old)")
            replaceEditText(app, with: new)
            XCTAssertEqual(field.value as? String, new)
            app.buttons["edit-save"].tap()
            assertEditClosed(app, showing: new)
        }
        XCTAssertEqual(textsTopToBottom(app), ["Groceries", "Buy milk", "Cafe", "Café"])
        XCTAssertEqual(requestBodies(server, "PATCH", "/groups/1"), [#"{"name":"Groceries"}"#])
        XCTAssertEqual(requestBodies(server, "PATCH", "/groups/3"), [#"{"name":"Café"}"#])
        XCTAssertEqual(patchCount(server), 2)
        keepScreenshot(app, named: "qa-AC119")
    }

    func testAC121MessageHidesOnEditAndComesBackOnSave() throws {
        let (server, url) = try startServer()
        let app = launchForEditing(server, url, groups: Self.groceriesAndWork, todos: Self.milkInGroceries)

        let field = openEdit(app, "Rename Groceries")
        replaceEditText(app, with: "Work")
        app.buttons["edit-save"].tap()
        assertMessageUnderField(app, Self.taken, text: "Work")

        let message = element(app, "edit-error")
        app.typeText(XCUIKeyboardKey.delete.rawValue)
        XCTAssertEqual(field.value as? String, "Wor")
        XCTAssertTrue(message.waitForNonExistence(timeout: 5), "deleting the 'k' must hide the message")

        app.typeText("k")
        XCTAssertEqual(field.value as? String, "Work")
        pause(seconds: 1) // a message would show by now
        XCTAssertFalse(message.exists, "the message must wait for Save")
        keepScreenshot(app, named: "AC121 no message before Save")

        app.buttons["edit-save"].tap()
        assertMessageUnderField(app, Self.taken, text: "Work")
        XCTAssertEqual(patchCount(server), 0)
        pause(seconds: 2) // the test's typing hides the on-screen keyboard for a moment
        keepScreenshot(app, named: "qa-AC121")
    }

    func testAC123RenamedGroupKeepsPlaceTasksAndPick() throws {
        let (server, url) = try startServer()
        server.stub("PATCH", "/groups/1", .init(status: 200, body: #"{"id":1,"name":"Food"}"#))
        server.stub("POST", "/todos", .init(status: 201, body: #"{"id":2,"title":"Rice","done":false,"groupId":1}"#))
        let app = launchForEditing(server, url, groups: Self.groceriesAndWork, todos: Self.milkInGroceries)

        pickGroup(app, "Groceries")
        _ = openEdit(app, "Rename Groceries")
        replaceEditText(app, with: "Food")
        app.buttons["edit-save"].tap()
        assertEditClosed(app, showing: "Food")
        XCTAssertEqual(textsTopToBottom(app), ["Food", "Buy milk", "Work"])
        XCTAssertEqual(pickedGroup(app), "Food")
        XCTAssertEqual(pickerOptions(app), ["No group", "Food", "Work"])
        XCTAssertEqual(requestBodies(server, "PATCH", "/groups/1"), [#"{"name":"Food"}"#])
        XCTAssertEqual(patchCount(server), 1)

        let taskField = app.textFields["new-task-field"]
        taskField.tap()
        taskField.typeText("Rice")
        app.buttons["add-button"].tap()
        XCTAssertTrue(staticText(app, "Rice").waitForExistence(timeout: 10), "task not added")
        dismissKeyboard(app)
        XCTAssertEqual(textsTopToBottom(app), ["Food", "Buy milk", "Rice", "Work"])
        XCTAssertEqual(pickedGroup(app), "Food")
        // The stub decides where the task shows, so the request must name the group too.
        let bodies = postBodies(server, "/todos")
        XCTAssertEqual(bodies.count, 1)
        let sent = try JSONSerialization.jsonObject(with: Data(bodies[0].utf8)) as? NSDictionary
        XCTAssertEqual(sent, ["title": "Rice", "groupId": 1])
        keepScreenshot(app, named: "qa-AC123")
    }

    func testAC144ConflictShowsTheAPIMessage() throws {
        let (server, url) = try startServer()
        server.stub("PATCH", "/groups/1", .init(status: 409, body: #"{"error":"group already exists"}"#))
        let app = launchForEditing(server, url, groups: Self.groceriesAndWork, todos: Self.milkInGroceries)

        _ = openEdit(app, "Rename Groceries")
        replaceEditText(app, with: "Food")
        app.buttons["edit-save"].tap()
        assertMessageUnderField(app, "group already exists", text: "Food")
        XCTAssertEqual(requestBodies(server, "PATCH", "/groups/1"), [#"{"name":"Food"}"#])
        XCTAssertEqual(patchCount(server), 1)
        pause(seconds: 2) // the test's typing hides the on-screen keyboard for a moment
        keepScreenshot(app, named: "qa-AC144")
    }

    // MARK: - Helpers

    /// `message` shows under the open field, which still holds `text`.
    private func assertMessageUnderField(_ app: XCUIApplication, _ message: String, text: String) {
        let error = element(app, "edit-error")
        XCTAssertTrue(error.waitForExistence(timeout: 10), "no message for '\(text)'")
        XCTAssertEqual(error.label, message)
        let field = app.textFields["edit-field"]
        XCTAssertEqual(field.value as? String, text, "the typed text must stay")
        XCTAssertGreaterThanOrEqual(error.frame.minY, field.frame.maxY, "the message must be under the field")
    }
}
