import XCTest

@MainActor
final class LookUITests: XCTestCase {
    private static let groceries = #"[{"id":1,"name":"Groceries"}]"#
    private static let milkInGroceries = #"[{"id":1,"title":"Buy milk","done":false,"groupId":1}]"#
    private static let screenColor: UInt32 = 0xF2F2F5
    private static let accentColor: UInt32 = 0x2F5BEA

    /// The screen colour reaches the top and the bottom edge of the screen.
    private func assertScreenColorEdgeToEdge(_ app: XCUIApplication) {
        let screen = app.frame
        assertColor(app, at: CGPoint(x: 8, y: 8), is: Self.screenColor, "top edge")
        assertColor(app, at: CGPoint(x: 8, y: screen.midY), is: Self.screenColor, "left edge")
        assertColor(app, at: CGPoint(x: 8, y: screen.maxY - 8), is: Self.screenColor, "bottom edge")
    }

    func testAC155TitleAndControlsAreInOrder() throws {
        let (server, url) = try startServer()
        server.stub("GET", "/groups", .init(status: 200, body: Self.groceries))
        server.stub("GET", "/todos", .init(status: 200, body: Self.milkInGroceries))
        let app = launchApp(apiBaseURL: url)

        let title = app.staticTexts["app-title"]
        XCTAssertTrue(title.waitForExistence(timeout: 10), "no title")
        XCTAssertEqual(title.label, "To-do")
        XCTAssertEqual(title.frame.minX, 16, accuracy: 1)
        let taskField = app.textFields["new-task-field"].frame
        let groupField = app.textFields["new-group-field"].frame
        let search = app.textFields["search-field"].frame
        let line = element(app, "progress-line").frame
        XCTAssertEqual(line.minY - title.frame.maxY, 12, accuracy: 1, "title to progress line")
        XCTAssertEqual(taskField.minY - line.maxY, 12, accuracy: 1, "progress line to add row")
        XCTAssertEqual(groupField.minY - taskField.maxY, 8, accuracy: 1, "add row to New group row")
        XCTAssertEqual(search.minY - groupField.maxY, 8, accuracy: 1, "New group row to search field")
        XCTAssertLessThanOrEqual(search.maxY, element(app, "todo-list").frame.minY)
        for field in [taskField, groupField, search] {
            XCTAssertEqual(field.minX, 16, accuracy: 1, "leading edge")
        }
        for lastInRow in [app.buttons["add-button"].frame, app.buttons["create-group-button"].frame, search] {
            XCTAssertEqual(lastInRow.maxX, app.frame.maxX - 16, accuracy: 1, "trailing edge")
        }
        keepScreenshot(app, named: "qa-AC155")
    }

    func testAC155NoTitleWhileLoading() throws {
        let (server, url) = try startServer()
        server.stub("GET", "/todos", .init(status: 200, body: "[]", delay: 6))
        let app = launchApp(apiBaseURL: url)

        XCTAssertTrue(element(app, "loading").waitForExistence(timeout: 5), "not loading")
        XCTAssertFalse(element(app, "app-title").exists)
        assertScreenColorEdgeToEdge(app)
        XCTAssertTrue(element(app, "loading").exists, "loading ended before the checks did")
        keepScreenshot(app, named: "AC155 loading, no title")

        XCTAssertTrue(element(app, "app-title").waitForExistence(timeout: 10), "no title after loading")
    }

    func testAC155NoTitleWhenServerIsDown() throws {
        let app = launchApp(apiBaseURL: try StubServer.closedPortURL())
        XCTAssertTrue(staticText(app, "Can't reach the server").waitForExistence(timeout: 15))
        XCTAssertFalse(element(app, "app-title").exists)
        assertScreenColorEdgeToEdge(app)
        keepScreenshot(app, named: "AC155 server down, no title")
    }

    func testAC156ControlsMatchTheStatedValues() throws {
        let longName = String(repeating: "W", count: 50)
        let (server, url) = try startServer()
        server.stub("GET", "/groups", .init(status: 200, body: #"[{"id":1,"name":"\#(longName)"}]"#))
        server.stub("GET", "/todos", .init(status: 200, body: "[]"))
        let app = launchApp(apiBaseURL: url)
        XCTAssertTrue(element(app, "new-task-field").waitForExistence(timeout: 10), "did not load")

        for identifier in ["new-task-field", "group-picker", "add-button",
                           "new-group-field", "create-group-button", "search-field"] {
            XCTAssertEqual(element(app, identifier).frame.height, 44, accuracy: 1, identifier)
        }

        assertScreenColorEdgeToEdge(app)
        // Near the right or left edge, where a control has no text.
        let fills: [(id: String, color: UInt32, inset: CGFloat)] = [
            ("new-task-field", 0xFFFFFF, -6), ("new-group-field", 0xFFFFFF, -6), ("search-field", 0xE4E4E9, -6),
            ("group-picker", 0xFFFFFF, 5), ("add-button", Self.accentColor, 7),
            ("create-group-button", Self.screenColor, 6),
        ]
        for (identifier, color, inset) in fills {
            let frame = element(app, identifier).frame
            let x = inset < 0 ? frame.maxX + inset : frame.minX + inset
            assertColor(app, at: CGPoint(x: x, y: frame.midY), is: color, "\(identifier) fill")
            assertColor(app, at: CGPoint(x: frame.minX + 1, y: frame.minY + 1), is: Self.screenColor,
                        "\(identifier) has no round corner")
        }
        let create = element(app, "create-group-button").frame
        assertColor(app, at: CGPoint(x: create.minX + 0.5, y: create.midY), is: Self.accentColor,
                    "Create group border")

        XCTAssertLessThanOrEqual(app.buttons["group-picker"].frame.width, 112, "No group")
        keepScreenshot(app, named: "qa-AC156")

        pickGroup(app, longName)
        XCTAssertLessThanOrEqual(app.buttons["group-picker"].frame.width, 112, "long group name")
        keepScreenshot(app, named: "AC156 long group name")
    }

    /// A test cannot see that a title is cut: the screenshots show that.
    func testAC156PickerStaysReadableAtALargeTextSize() throws {
        let (server, url) = try startServer()
        server.stub("GET", "/todos", .init(status: 200, body: "[]"))
        for textSize in [UIContentSizeCategory.accessibilityLarge, .accessibilityExtraExtraExtraLarge] {
            let app = launchApp(apiBaseURL: url, textSize: textSize)
            let field = app.textFields["new-task-field"]
            XCTAssertTrue(field.waitForExistence(timeout: 10), "did not load")
            keepScreenshot(app, named: "AC156 picker at \(textSize.rawValue)")

            let picker = app.buttons["group-picker"]
            XCTAssertGreaterThan(picker.frame.width, 112, "picker at \(textSize.rawValue)")
            XCTAssertGreaterThanOrEqual(field.frame.width, 100, "New task field at \(textSize.rawValue)")
            for control in [field, picker, app.buttons["add-button"]] {
                XCTAssertTrue(app.frame.contains(control.frame), "\(control) is outside the window")
                XCTAssertTrue(control.isHittable, "\(control) cannot be tapped")
            }
        }
    }

    func testAC156WholeFieldBoxTakesTheTap() throws {
        let (server, url) = try startServer()
        server.stub("GET", "/todos", .init(status: 200, body: "[]"))
        let app = launchApp(apiBaseURL: url, softwareKeyboard: true)
        let field = app.textFields["new-task-field"]
        XCTAssertTrue(field.waitForExistence(timeout: 10), "did not load")
        XCTAssertEqual(field.label, "New task")
        XCTAssertEqual(field.placeholderValue, "New task")

        field.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0))
            .withOffset(CGVector(dx: 0, dy: 3))
            .tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5), "a tap on the padding does not focus")
        XCTAssertEqual(field.value(forKey: "hasKeyboardFocus") as? Bool, true)
        field.typeText("Milk")
        keepScreenshot(app, named: "AC156 focused by a tap on the padding")

        field.typeText("\n")
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 5), "Return must hide the keyboard")
        XCTAssertEqual(field.value as? String, "Milk")
        XCTAssertTrue(server.recordedRequests.allSatisfy { $0.method == "GET" }, "Return must send nothing")
    }

    func testAC162OtherStatesKeepTheirText() throws {
        let (server, url) = try startServer()
        server.stub("GET", "/todos", .init(status: 200, body: "[]"))
        server.stub("POST", "/todos", .init(status: 400, body: #"{"error":"title must be 1-200 characters"}"#))
        let app = launchApp(apiBaseURL: url)

        XCTAssertTrue(staticText(app, "Nothing to do. Add your first task.").waitForExistence(timeout: 10))
        XCTAssertEqual(element(app, "empty-state").frame.midX, app.frame.midX, accuracy: 1)
        keepScreenshot(app, named: "qa-AC162")

        let field = app.textFields["new-task-field"]
        field.tap()
        field.typeText("Milk")
        app.buttons["add-button"].tap()
        let message = staticText(app, "title must be 1-200 characters")
        XCTAssertTrue(message.waitForExistence(timeout: 10), "API message not shown")
        XCTAssertGreaterThanOrEqual(message.frame.minY, field.frame.maxY)
        XCTAssertLessThanOrEqual(message.frame.maxY, app.textFields["new-group-field"].frame.minY)
        XCTAssertEqual(message.frame.minX, 28, accuracy: 1)
        keepScreenshot(app, named: "AC162 message under the task field")

        server.stub("POST", "/todos", .init(status: 201, body: #"{"id":1,"title":"Milk","done":false}"#))
        app.buttons["add-button"].tap()
        XCTAssertTrue(element(app, "todo-title-1").waitForExistence(timeout: 10), "task not added")
        let search = app.textFields["search-field"]
        search.tap()
        search.typeText("xyz")
        XCTAssertTrue(staticText(app, "No tasks match your search.").waitForExistence(timeout: 5))
        keepScreenshot(app, named: "AC162 no match")
    }
}
