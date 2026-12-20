import XCTest

@MainActor
final class GroupControlsUITests: XCTestCase {
    private static let groceriesAndWork = #"[{"id":1,"name":"Groceries"},{"id":2,"name":"Work"}]"#
    private static let milkInGroceries = #"[{"id":1,"title":"Buy milk","done":false,"groupId":1}]"#
    private static let controlIds = ["new-group-field", "create-group-button", "group-picker"]

    func testAC102NewGroupRowSitsBetweenAddRowAndSearchField() throws {
        let (server, url) = try startServer()
        server.stub("GET", "/groups", .init(status: 200, body: Self.groceriesAndWork))
        server.stub("GET", "/todos", .init(status: 200, body: Self.milkInGroceries))
        let app = launchApp(apiBaseURL: url)

        let groupField = element(app, "new-group-field")
        XCTAssertTrue(groupField.waitForExistence(timeout: 10), "New group field missing")
        XCTAssertEqual(groupField.placeholderValue, "New group")
        let taskField = element(app, "new-task-field").frame
        let search = element(app, "search-field").frame
        XCTAssertGreaterThan(groupField.frame.minY, taskField.maxY)
        XCTAssertLessThan(groupField.frame.maxY, search.minY)
        XCTAssertLessThanOrEqual(search.maxY, element(app, "todo-list").frame.minY)

        let create = app.buttons["create-group-button"]
        XCTAssertEqual(create.label, "Create group")
        XCTAssertEqual(create.frame.midY, groupField.frame.midY, accuracy: 2)
        XCTAssertGreaterThanOrEqual(create.frame.minX, groupField.frame.maxX)
        let picker = app.buttons["group-picker"].frame
        XCTAssertEqual(picker.midY, taskField.midY, accuracy: 2)
        XCTAssertGreaterThanOrEqual(picker.minX, taskField.maxX)
        XCTAssertLessThanOrEqual(picker.maxX, app.buttons["add-button"].frame.minX)
        keepScreenshot(app, named: "AC102 New group row and Group picker")
    }

    func testAC102NoGroupControlsWhenServerIsDown() throws {
        let app = launchApp(apiBaseURL: try StubServer.closedPortURL())
        XCTAssertTrue(staticText(app, "Can't reach the server").waitForExistence(timeout: 10))
        for identifier in Self.controlIds {
            XCTAssertFalse(element(app, identifier).exists, "\(identifier) still visible")
        }
        keepScreenshot(app, named: "AC102 server down, no group controls")
    }

    func testAC102LongGroupNameLeavesTaskFieldUsable() throws {
        let longName = String(repeating: "W", count: 50)
        let (server, url) = try startServer()
        server.stub("GET", "/groups", .init(status: 200, body: #"[{"id":1,"name":"\#(longName)"}]"#))
        server.stub("GET", "/todos", .init(status: 200, body: "[]"))
        let app = launchApp(apiBaseURL: url)

        pickGroup(app, longName)
        let window = app.windows.firstMatch.frame
        let taskField = element(app, "new-task-field").frame
        XCTAssertGreaterThanOrEqual(taskField.width, 100)
        for identifier in ["group-picker", "add-button"] {
            let button = app.buttons[identifier]
            XCTAssertTrue(button.isHittable, "\(identifier) not hittable")
            XCTAssertGreaterThanOrEqual(button.frame.minX, window.minX, identifier)
            XCTAssertLessThanOrEqual(button.frame.maxX, window.maxX, identifier)
        }
        let picker = app.buttons["group-picker"].frame
        XCTAssertLessThan(picker.height, 2 * taskField.height, "long name wraps")
        keepScreenshot(app, named: "AC102 long group name picked")

        pickGroup(app, "No group")
        XCTAssertLessThan(app.buttons["group-picker"].frame.width, picker.width, "picker kept the long name's width")
    }

    func testAC68PickerListsNoGroupThenGroupsAndStartsOnNoGroup() throws {
        let (server, url) = try startServer()
        server.stub("GET", "/groups", .init(status: 200, body: Self.groceriesAndWork))
        server.stub("GET", "/todos", .init(status: 200, body: "[]"))
        let app = launchApp(apiBaseURL: url)

        XCTAssertEqual(pickerOptions(app), ["No group", "Groceries", "Work"])
        XCTAssertEqual(pickedGroup(app), "No group")
        pickGroup(app, "Work")
        XCTAssertEqual(pickedGroup(app), "Work")
        app.terminate()

        let relaunched = launchApp(apiBaseURL: url)
        XCTAssertTrue(relaunched.buttons["group-picker"].waitForExistence(timeout: 10))
        XCTAssertEqual(pickedGroup(relaunched), "No group")
        keepScreenshot(relaunched, named: "AC68 No group again after relaunch")
    }

    func testAC68GroupCalledNoGroupIsItsOwnOption() throws {
        let (server, url) = try startServer()
        server.stub("GET", "/groups", .init(status: 200, body: #"[{"id":1,"name":"No group"}]"#))
        server.stub("GET", "/todos", .init(status: 200, body: "[]"))
        let app = launchApp(apiBaseURL: url)

        var options = openGroupPicker(app)
        XCTAssertEqual(options.map(\.label), ["No group", "No group"])
        XCTAssertEqual(options.map(\.isSelected), [true, false])
        options[1].tap()
        waitForGroupMenuToClose(app)
        options = openGroupPicker(app)
        XCTAssertEqual(options.map(\.isSelected), [false, true])
        keepScreenshot(app, named: "AC68 group called No group picked")
    }

    private func assertOnlyTheSevenButtons(_ app: XCUIApplication) {
        XCTAssertEqual(app.buttons.count, 7)
        for identifier in ["add-button", "create-group-button", "group-picker", "rename-group-1", "edit-todo-1",
                           "delete-group-1", "delete-todo-1"] {
            XCTAssertTrue(app.buttons[identifier].exists, "\(identifier) missing")
        }
        let allowedLabels = ["Rename": ["Rename Groceries"], "Delete": ["Delete Buy milk", "Delete Groceries"]]
        for word in ["Rename", "Delete", "Move", "Collapse", "Reorder"] {
            let matches = app.descendants(matching: .any)
                .matching(NSPredicate(format: "label CONTAINS[c] %@", word))
            XCTAssertEqual(matches.allElementsBoundByIndex.map(\.label).sorted(), allowedLabels[word] ?? [],
                           "unexpected control labelled like \"\(word)\"")
        }
    }

    func testAC108NoOutOfScopeGroupControls() throws {
        let (server, url) = try startServer()
        server.stub("GET", "/groups", .init(status: 200, body: #"[{"id":1,"name":"Groceries"}]"#))
        server.stub("GET", "/todos", .init(status: 200, body: Self.milkInGroceries))
        let app = launchApp(apiBaseURL: url)

        let title = element(app, "todo-title-1")
        XCTAssertTrue(title.waitForExistence(timeout: 10), "list did not load")
        let heading = element(app, "group-heading-1").firstMatch
        XCTAssertEqual(heading.label, "Groceries")
        assertOnlyTheSevenButtons(app)

        for target in [heading, title] {
            target.swipeLeft()
            target.swipeRight()
        }
        pause(seconds: 1)
        assertOnlyTheSevenButtons(app)
        XCTAssertEqual(heading.label, "Groceries")
        XCTAssertTrue(server.recordedRequests.filter { $0.method != "GET" }.isEmpty, "swiping must send nothing")
        keepScreenshot(app, named: "AC108 no out-of-scope group controls")
    }
}
