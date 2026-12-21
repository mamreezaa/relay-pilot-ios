import XCTest

/// The progress line at larger text sizes, and its place while the list scrolls or the keyboard is open.
@MainActor
final class ProgressTextSizeUITests: XCTestCase {
    private static let accent: UInt32 = 0x2F5BEA
    private static let largeSizes: [UIContentSizeCategory] = [.accessibilityLarge, .accessibilityExtraExtraExtraLarge]

    /// Launches the app with `count` tasks called 'Task <id>' in no group, the first `done` of them done.
    private func launchTasks(_ server: StubServer, _ url: URL, count: Int, done: Int = 0,
                             softwareKeyboard: Bool = false, textSize: UIContentSizeCategory?) -> XCUIApplication {
        let todos = (1...count).map { #"{"id":\#($0),"title":"Task \#($0)","done":\#($0 <= done),"groupId":null}"# }
        return launchList(server, url, groups: "[]", todos: "[\(todos.joined(separator: ","))]",
                          softwareKeyboard: softwareKeyboard, textSize: textSize)
    }

    /// The size's name in messages and screenshots.
    private func name(_ textSize: UIContentSizeCategory?) -> String {
        textSize?.rawValue ?? "the default size"
    }

    private func assertSameFrame(_ frame: CGRect, _ before: CGRect, _ message: String, line: UInt = #line) {
        for edge in [\CGRect.minX, \.maxX, \.minY, \.maxY] {
            XCTAssertEqual(frame[keyPath: edge], before[keyPath: edge], accuracy: 0.5,
                           "\(message): \(frame), before \(before)", line: line)
        }
    }

    /// The bar ends the line and is 6 high: the pixels in its colour, from 12 above its top to 6 below its bottom.
    private func assertBarIsSixHigh(_ app: XCUIApplication, _ line: CGRect, _ message: String) {
        let height: CGFloat = 24
        let column = colors(app, in: CGRect(x: line.midX, y: line.maxY - 18, width: 0, height: height))
        let accent = [16, 8, 0].map { Int((Self.accent >> $0) & 0xFF) }
        let filled = column.count { zip($0, accent).allSatisfy { abs($0 - $1) <= 3 } }
        XCTAssertEqual(CGFloat(filled) * height / CGFloat(column.count), 6, accuracy: 0.5, "bar at \(message)")
    }

    /// A test cannot see that a text is cut: the screenshots show that.
    func testAC252TextsGrowAndTheBarDoesNot() throws {
        let (server, url) = try startServer()
        var app = launchTasks(server, url, count: 12, done: 10, textSize: nil)
        assertProgress(app, "83%, 10 of 12 tasks done")
        let defaultLine = element(app, "progress-line").frame
        assertBarIsSixHigh(app, defaultLine, name(nil))
        keepScreenshot(app, named: "AC252 default size")

        for textSize in Self.largeSizes {
            app = launchTasks(server, url, count: 12, done: 10, textSize: textSize)
            assertProgress(app, "83%, 10 of 12 tasks done", "at \(name(textSize))")
            let line = element(app, "progress-line").frame
            XCTAssertTrue(app.frame.contains(line), "the line leaves the window at \(name(textSize)): \(line)")
            XCTAssertGreaterThan(line.height, defaultLine.height, "height at \(name(textSize))")
            assertBarIsSixHigh(app, line, name(textSize))
            if textSize == Self.largeSizes.last {
                keepScreenshot(app, named: "qa-AC252")
            } else {
                keepScreenshot(app, named: "AC252 \(name(textSize))")
            }
        }
    }

    /// Three-digit numbers at the largest size. The screenshot shows whether they are in full.
    func testAC252LongNumbersAreNotCut() throws {
        let (server, url) = try startServer()
        let app = launchTasks(server, url, count: 120, done: 100, textSize: .accessibilityExtraExtraExtraLarge)
        assertProgress(app, "83%, 100 of 120 tasks done")
        let line = element(app, "progress-line").frame
        XCTAssertTrue(app.frame.contains(line), "the line leaves the window: \(line)")
        keepScreenshot(app, named: "AC252 long numbers")
    }

    func testAC253OnlyTheListScrolls() throws {
        let (server, url) = try startServer()
        for textSize in [nil] + Self.largeSizes {
            let app = launchTasks(server, url, count: 20, textSize: textSize)
            let size = name(textSize)
            let title = app.staticTexts["app-title"], line = element(app, "progress-line")
            let list = element(app, "todo-list"), firstTask = element(app, "todo-title-1")
            let before = (title: title.frame, line: line.frame, task: firstTask.frame)
            XCTAssertTrue(list.isHittable, "the list cannot be swiped at \(size): \(list.frame)")

            list.swipeUp()
            pause(seconds: 1) // the list comes to rest
            // A row that is scrolled far away no longer exists.
            XCTAssertTrue(!firstTask.exists || firstTask.frame.minY < before.task.minY - 20,
                          "the list did not scroll at \(size)")
            assertSameFrame(title.frame, before.title, "title at \(size)")
            assertSameFrame(line.frame, before.line, "line at \(size)")
            XCTAssertTrue(app.frame.contains(title.frame), "the title leaves the window at \(size): \(title.frame)")
            XCTAssertGreaterThanOrEqual(line.frame.minY, title.frame.maxY, "line above the title at \(size)")
            XCTAssertLessThanOrEqual(line.frame.maxY, app.textFields["new-task-field"].frame.minY,
                                     "line below the add row at \(size)")
            if textSize == Self.largeSizes.last {
                keepScreenshot(app, named: "qa-AC253")
            } else {
                keepScreenshot(app, named: "AC253 scrolled at \(size)")
            }
        }
    }

    func testAC253LineStaysUnderTheTitleWithTheKeyboardOpen() throws {
        let (server, url) = try startServer()
        let app = launchTasks(server, url, count: 20, softwareKeyboard: true, textSize: .accessibilityLarge)
        let title = app.staticTexts["app-title"], line = element(app, "progress-line")
        let before = (title: title.frame, line: line.frame)

        _ = openEdit(app, "Edit Task 1")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5), "no keyboard")
        pause(seconds: 1) // the keyboard slides in
        XCTAssertLessThan(app.keyboards.firstMatch.frame.minY, app.frame.maxY, "the keyboard is not on the screen")
        keepScreenshot(app, named: "AC253 keyboard open")
        assertSameFrame(title.frame, before.title, "title")
        assertSameFrame(line.frame, before.line, "line")
        XCTAssertEqual(line.frame.minY - title.frame.maxY, 12, accuracy: 1, "title to line")
    }

    /// With both messages at the largest size, the title, the line and the controls need more height than there is
    /// above the keyboard.
    func testAC253LineStaysInPlaceWhenHeightIsShort() throws {
        let (server, url) = try startServer()
        server.stub("POST", "/todos", .init(status: 400, body: #"{"error":"title must be 1-200 characters"}"#))
        server.stub("POST", "/groups", .init(status: 409, body: #"{"error":"group already exists"}"#))
        let app = launchTasks(server, url, count: 20, softwareKeyboard: true,
                              textSize: .accessibilityExtraExtraExtraLarge)
        let title = app.staticTexts["app-title"], line = element(app, "progress-line")
        let before = (title: title.frame, line: line.frame)

        for (field, button, message) in [("new-task-field", "add-button", "add-error"),
                                         ("new-group-field", "create-group-button", "group-error")] {
            type(app, "Work", into: field)
            app.buttons[button].tap()
            XCTAssertTrue(element(app, message).waitForExistence(timeout: 10), "no \(message)")
        }
        pause(seconds: 2) // the test's typing hides the on-screen keyboard for a moment
        keepScreenshot(app, named: "AC253 both messages with the keyboard open")
        // The bar with suggestions above the keys takes height too.
        let keyboardTop = element(app, "SystemInputAssistantView").firstMatch.frame.minY
        XCTAssertGreaterThan(element(app, "search-field").frame.maxY, keyboardTop, "there is height enough")
        assertSameFrame(title.frame, before.title, "title")
        assertSameFrame(line.frame, before.line, "line")
    }
}
