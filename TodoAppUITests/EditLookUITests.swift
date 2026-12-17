import XCTest

@MainActor
final class EditLookUITests: XCTestCase {
    private static let groceriesAndWork = #"[{"id":1,"name":"Groceries"},{"id":2,"name":"Work"}]"#
    private static let milkInGroceries = #"[{"id":1,"title":"Buy milk","done":false,"groupId":1}]"#
    private static let screenColor: UInt32 = 0xF2F2F5
    private static let cardColor: UInt32 = 0xFFFFFF
    private static let accentColor: UInt32 = 0x2F5BEA
    private static let errorColor: UInt32 = 0xB3261E
    private static let taken = "A group with this name already exists"

    func testAC159EditModeIsOneLine() throws {
        let (server, url) = try startServer()
        let app = launchForEditing(server, url, groups: Self.groceriesAndWork, todos: Self.milkInGroceries)

        openEditWithoutSelection(app, "Edit Buy milk", text: "Buy milk")
        keepScreenshot(app, named: "qa-AC159")
        assertOneLine(app, ["todo-icon-1", "edit-field", "edit-cancel", "edit-save"])
        XCTAssertEqual(element(app, "todo-icon-1").frame.minX, 32, accuracy: 1, "icon")
        assertControls(app, border: Self.accentColor, behindSave: Self.cardColor)

        // 2 above and below the field: the group's only task, so the card is the edit line.
        let field = app.textFields["edit-field"].frame
        for y in [field.minY - 1, field.maxY + 1] {
            assertColor(app, at: CGPoint(x: field.maxX - 20, y: y), is: Self.cardColor, "card around the field")
        }
        for y in [field.minY - 3, field.maxY + 3] {
            assertColor(app, at: CGPoint(x: field.maxX - 20, y: y), is: Self.screenColor, "screen around the card")
        }

        openEditWithoutSelection(app, "Rename Groceries", text: "Groceries")
        assertOneLine(app, ["edit-field", "edit-cancel", "edit-save"])
        XCTAssertEqual(app.textFields["edit-field"].frame.minX, 16, accuracy: 1, "the field starts at the card's edge")
        let icons = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'todo-icon-'"))
        XCTAssertEqual(icons.allElementsBoundByIndex.map(\.identifier), ["todo-icon-1"], "only the task's icon")
        XCTAssertGreaterThan(icons.firstMatch.frame.minY, app.textFields["edit-field"].frame.maxY, "icon in the rename line")
        assertControls(app, border: Self.accentColor, behindSave: Self.screenColor)
        keepScreenshot(app, named: "AC159 group in edit mode")
    }

    func testAC160ErrorAndDisabledStatesAreVisible() throws {
        let (server, url) = try startServer()
        let app = launchForEditing(server, url, groups: Self.groceriesAndWork, todos: Self.milkInGroceries)

        _ = openEdit(app, "Rename Groceries")
        replaceEditText(app, with: "Work")
        app.buttons["edit-save"].tap()
        let message = element(app, "edit-error")
        XCTAssertTrue(message.waitForExistence(timeout: 10), "no message")
        XCTAssertEqual(message.label, Self.taken)
        pause(seconds: 2) // the test's typing hides the on-screen keyboard for a moment
        keepScreenshot(app, named: "qa-AC160")

        assertControls(app, border: Self.errorColor, behindSave: Self.screenColor)
        let field = app.textFields["edit-field"].frame
        XCTAssertGreaterThanOrEqual(message.frame.minY, field.maxY, "message under the field")
        XCTAssertEqual(message.frame.minX, 32, accuracy: 1, "message 16 from the card's edge")
        let firstRow = element(app, "todo-title-1").frame.midY - 24
        XCTAssertLessThanOrEqual(message.frame.maxY, firstRow, "message above the first task")
        assertTextColor(app, message.frame, is: [0xB3, 0x26, 0x1E], "message")
        assertTextColor(app, app.buttons["edit-save"].frame, is: [0x2F, 0x5B, 0xEA], "Save")

        replaceEditText(app, with: "")
        XCTAssertFalse(app.buttons["edit-save"].isEnabled, "Save with an empty field")
        XCTAssertTrue(message.waitForNonExistence(timeout: 5), "the message must hide")
        pause(seconds: 1) // the row comes to rest
        assertControls(app, border: Self.accentColor, behindSave: Self.screenColor)
        // #2F5BEA at 45% on #F2F2F5.
        assertTextColor(app, app.buttons["edit-save"].frame, is: [154, 174, 240], "disabled Save")
        keepScreenshot(app, named: "AC160 disabled Save")
    }

    /// The row gets lower when the message hides. At the end of a scrolled list that also moves the rows.
    func testAC121FieldKeepsTheFocusWhenTheMessageHides() throws {
        let todos = (1...20).map { #"{"id":\#($0),"title":"Task \#($0)","done":false,"groupId":2}"# }
        let (server, url) = try startServer()
        for id in [1, 20] {
            server.stub("PATCH", "/todos/\(id)", .init(
                status: 400, body: #"{"error":"title must be 1-200 characters"}"#))
        }
        server.stub("PATCH", "/groups/3", .init(status: 409, body: #"{"error":"group already exists"}"#))
        let app = launchForEditing(
            server, url, groups: #"[{"id":2,"name":"Work"},{"id":3,"name":"Home"}]"#,
            todos: "[\(todos.joined(separator: ","))]")
        let lastPencil = app.buttons["rename-group-3"]

        for pencil in ["Edit Task 1", "Edit Task 20", "Rename Home"] {
            if pencil != "Edit Task 1" {
                for _ in 0..<10 where !(lastPencil.exists && lastPencil.isHittable) {
                    element(app, "todo-list").swipeUp()
                }
            }
            assertFocusStaysWhenTheMessageHides(app, pencil)
            keepScreenshot(app, named: "AC121 \(pencil) after the message")
            app.buttons["edit-cancel"].tap()
        }
    }

    func testAC160EditLineIsUsableAtALargeTextSize() throws {
        let (server, url) = try startServer()
        server.stub("GET", "/groups", .init(status: 200, body: Self.groceriesAndWork))
        server.stub("GET", "/todos", .init(status: 200, body: Self.milkInGroceries))
        server.stub("PATCH", "/todos/1", .init(status: 400, body: #"{"error":"title must be 1-200 characters"}"#))
        let app = launchApp(apiBaseURL: url, softwareKeyboard: true, textSize: .accessibilityLarge)

        for (pencil, text, name) in [("Edit Buy milk", "Oat milk", "task"), ("Rename Groceries", "Work", "group")] {
            _ = openEdit(app, pencil)
            assertUsable(app, "\(name) in edit mode")
            replaceEditText(app, with: text)
            app.buttons["edit-save"].tap()
            let message = element(app, "edit-error")
            XCTAssertTrue(message.waitForExistence(timeout: 10), "no message for the \(name)")
            pause(seconds: 2) // the list scrolls
            assertUsable(app, "\(name) with a message")
            XCTAssertTrue(app.frame.contains(message.frame), "the message leaves the window: \(message.frame)")
            XCTAssertGreaterThanOrEqual(message.frame.minY, app.textFields["edit-field"].frame.maxY)
            keepScreenshot(app, named: "AC160 \(name) with a message at accessibility large")
            app.buttons["edit-cancel"].tap()
        }
    }

    // MARK: - Helpers

    /// Leaves the edit open. Types on the on-screen keyboard, because `typeText` hides it for a moment.
    private func assertFocusStaysWhenTheMessageHides(_ app: XCUIApplication, _ pencil: String) {
        let field = openEdit(app, pencil)
        replaceEditText(app, with: "Garden")
        app.buttons["edit-save"].tap()
        let message = element(app, "edit-error")
        XCTAssertTrue(message.waitForExistence(timeout: 10), "\(pencil): no message")
        pause(seconds: 1) // the list scrolls and the keyboard comes back
        let nextKey = key(app, "s")
        let shown = XCTNSPredicateExpectation(predicate: NSPredicate(format: "isHittable == true"), object: nextKey)
        XCTAssertEqual(XCTWaiter().wait(for: [shown], timeout: 10), .completed, "\(pencil): no on-screen keyboard")
        nextKey.tap()
        XCTAssertTrue(message.waitForNonExistence(timeout: 5), "\(pencil): the message must hide")
        pause(seconds: 1) // the row gets lower
        XCTAssertEqual(field.value(forKey: "hasKeyboardFocus") as? Bool, true, "\(pencil): the focus is lost")
        XCTAssertTrue(key(app, "x").isHittable, "\(pencil): the keyboard is gone")
        key(app, "x").tap()
        XCTAssertEqual((field.value as? String)?.lowercased(), "gardensx", pencil)
    }

    /// A letter of the on-screen keyboard. Its label is a capital while shift is on.
    private func key(_ app: XCUIApplication, _ letter: String) -> XCUIElement {
        app.keys.matching(NSPredicate(format: "label ==[c] %@", letter)).firstMatch
    }

    /// Opens the edit and types its `text` again: the handles of selected text have a shadow that tints the pixels.
    private func openEditWithoutSelection(_ app: XCUIApplication, _ pencilLabel: String, text: String) {
        let field = openEdit(app, pencilLabel)
        app.typeText(text)
        XCTAssertEqual(field.value as? String, text)
        pause(seconds: 2) // the test's typing hides the on-screen keyboard for a moment
    }

    /// From left to right, 4 apart and with the same mid-height.
    private func assertOneLine(_ app: XCUIApplication, _ identifiers: [String]) {
        let frames = identifiers.map { element(app, $0).frame }
        for (index, (left, right)) in zip(frames, frames.dropFirst()).enumerated() {
            XCTAssertEqual(right.minX - left.maxX, 4, accuracy: 1, "\(identifiers[index]) to the next")
            XCTAssertEqual(left.midY, right.midY, accuracy: 1, "\(identifiers[index]) and the next")
        }
        XCTAssertEqual(frames.last!.maxX, app.frame.maxX - 16 - 4, accuracy: 1, "end of the line")
    }

    /// The sizes of field and ×, the field's border and fill, and no fill on Save.
    private func assertControls(_ app: XCUIApplication, border: UInt32, behindSave: UInt32, line: UInt = #line) {
        let field = app.textFields["edit-field"].frame
        XCTAssertEqual(field.height, 44, accuracy: 1, "field height", line: line)
        assertColor(app, at: CGPoint(x: field.minX + 1, y: field.midY), is: border, "border", line: line)
        assertColor(app, at: CGPoint(x: field.minX + 1.5, y: field.midY), is: border, "border is 2 wide", line: line)
        assertColor(app, at: CGPoint(x: field.maxX - 4, y: field.midY), is: Self.cardColor, "field fill", line: line)
        let cancel = app.buttons["edit-cancel"].frame
        XCTAssertEqual(cancel.width, 44, accuracy: 1, "× width", line: line)
        XCTAssertEqual(cancel.height, 44, accuracy: 1, "× height", line: line)
        let save = app.buttons["edit-save"].frame
        for point in [CGPoint(x: save.minX + 5, y: save.midY), CGPoint(x: save.maxX - 5, y: save.midY),
                      CGPoint(x: save.midX, y: save.minY + 5)] {
            assertColor(app, at: point, is: behindSave, "around the Save text", line: line)
        }
    }

    /// The darkest pixel in `area`, which lies inside a letter, has this colour. The edges of letters are lighter.
    private func assertTextColor(_ app: XCUIApplication, _ area: CGRect, is expected: [Int], _ name: String) {
        let darkest = colors(app, in: area).min { $0.reduce(0, +) < $1.reduce(0, +) } ?? []
        XCTAssertEqual(darkest.count, 3, "no pixels")
        for (actual, wanted) in zip(darkest, expected) {
            XCTAssertEqual(actual, wanted, accuracy: 8, "\(name): \(darkest) is not \(expected)")
        }
    }

    private func assertUsable(_ app: XCUIApplication, _ state: String) {
        for identifier in ["edit-field", "edit-cancel", "edit-save"] {
            let control = element(app, identifier)
            XCTAssertTrue(control.isHittable, "\(identifier) cannot be tapped: \(state)")
            XCTAssertTrue(app.frame.contains(control.frame), "\(identifier) leaves the window: \(state)")
        }
        XCTAssertGreaterThanOrEqual(app.textFields["edit-field"].frame.width, 99.9, "field: \(state)")
    }
}
