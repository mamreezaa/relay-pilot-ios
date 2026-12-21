import XCTest

/// The colours of the progress line's bar.
enum ProgressBar {
    static let fill: UInt32 = 0x2F5BEA
    static let track: UInt32 = 0xDCDCE2
}

extension XCTestCase {
    /// Launches the app with `API_BASE_URL` pointing at `apiBaseURL`.
    ///
    /// With `softwareKeyboard` the on-screen keyboard shows also when the simulator has a hardware
    /// keyboard connected. Without it, it may exist for the test but lie below the screen.
    /// With `textSize` the app uses that text size instead of the simulator's.
    @MainActor
    func launchApp(apiBaseURL: URL, softwareKeyboard: Bool = false,
                   textSize: UIContentSizeCategory? = nil) -> XCUIApplication {
        let app = XCUIApplication()
        if let textSize { app.launchArguments += ["-UIPreferredContentSizeCategoryName", textSize.rawValue] }
        if softwareKeyboard { app.launchArguments += ["-AutomaticMinimizationEnabled", "NO"] }
        app.launchEnvironment["API_BASE_URL"] = apiBaseURL.absoluteString
        app.launch()
        return app
    }

    /// Attaches a screenshot of `app` that is kept even when the test passes.
    @MainActor
    func keepScreenshot(_ app: XCUIApplication, named name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    /// The pixel of the app at `point` (in points) has the sRGB colour `hex`, within 3 per channel.
    @MainActor
    func assertColor(_ app: XCUIApplication, at point: CGPoint, is hex: UInt32, _ message: String = "",
                     file: StaticString = #filePath, line: UInt = #line) {
        guard let actual = colors(app, in: CGRect(origin: point, size: .zero)).first else {
            return XCTFail("no pixel at \(point)", file: file, line: line)
        }
        let expected = channels(hex)
        XCTAssertTrue(pixelCount(hex, in: [actual]) == 1, "\(message): \(actual) at \(point) is not \(expected)",
                      file: file, line: line)
    }

    /// The number of `pixels` with the sRGB colour `hex`, within 3 per channel.
    func pixelCount(_ hex: UInt32, in pixels: [[Int]]) -> Int {
        let wanted = channels(hex)
        return pixels.count { zip($0, wanted).allSatisfy { abs($0 - $1) <= 3 } }
    }

    private func channels(_ hex: UInt32) -> [Int] {
        [16, 8, 0].map { Int((hex >> $0) & 0xFF) }
    }

    /// The sRGB colours (red, green, blue) of the app's pixels in `area` (in points), at least one pixel.
    @MainActor
    func colors(_ app: XCUIApplication, in area: CGRect) -> [[Int]] {
        guard let image = app.screenshot().image.cgImage else { return [] }
        let scale = CGFloat(image.width) / app.frame.width
        let width = max(1, Int(area.width * scale)), height = max(1, Int(area.height * scale))
        let pixels = CGRect(x: (area.minX * scale).rounded(.down), y: (area.minY * scale).rounded(.down),
                            width: CGFloat(width), height: CGFloat(height))
        // The screenshot may be in Display P3. Drawing it converts it.
        guard let cropped = image.cropping(to: pixels),
              let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
                                      bytesPerRow: width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
              let data = context.data else { return [] }
        context.draw(cropped, in: CGRect(x: 0, y: 0, width: width, height: height))
        return (0..<width * height).map { pixel in
            (0..<3).map { Int(data.load(fromByteOffset: pixel * 4 + $0, as: UInt8.self)) }
        }
    }

    @MainActor
    func startServer() throws -> (StubServer, URL) {
        continueAfterFailure = false
        let server = StubServer()
        let url = try server.start()
        addTeardownBlock { server.stop() }
        return (server, url)
    }

    @MainActor
    func element(_ app: XCUIApplication, _ identifier: String) -> XCUIElement {
        app.descendants(matching: .any)[identifier]
    }

    @MainActor
    func staticText(_ app: XCUIApplication, _ label: String) -> XCUIElement {
        app.staticTexts.matching(NSPredicate(format: "label == %@", label)).firstMatch
    }

    @MainActor
    func pause(seconds: TimeInterval) {
        _ = XCTWaiter.wait(for: [XCTestExpectation(description: "pause")], timeout: seconds)
    }

    /// Every element whose identifier starts with `todo-title-`.
    @MainActor
    func todoTitleRows(_ app: XCUIApplication) -> XCUIElementQuery {
        app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier BEGINSWITH 'todo-title-'"))
    }

    /// The heading of the group with this ID.
    @MainActor
    func heading(_ app: XCUIApplication, _ groupId: Int) -> XCUIElement {
        element(app, "group-heading-\(groupId)").firstMatch
    }

    /// All requests as "GET /todos", in alphabetical order: the two requests of a launch have no fixed order.
    @MainActor
    func sortedRequests(_ server: StubServer) -> [String] {
        server.recordedRequests.map { "\($0.method) \($0.path)" }.sorted()
    }

    /// The bodies of the `method` requests to `path`, oldest first.
    @MainActor
    func requestBodies(_ server: StubServer, _ method: String, _ path: String) -> [String] {
        server.recordedRequests
            .filter { $0.method == method && $0.path == path }
            .map { String(decoding: $0.body, as: UTF8.self) }
    }

    /// The bodies of the POST requests to `path`, oldest first.
    @MainActor
    func postBodies(_ server: StubServer, _ path: String) -> [String] {
        requestBodies(server, "POST", path)
    }

    /// The number of PATCH requests, to any path.
    @MainActor
    func patchCount(_ server: StubServer) -> Int {
        server.recordedRequests.filter { $0.method == "PATCH" }.count
    }

    /// The number of DELETE requests, to any path.
    @MainActor
    func deleteCount(_ server: StubServer) -> Int {
        server.recordedRequests.filter { $0.method == "DELETE" }.count
    }

    /// Launches the app with these lists. `todos` must hold a task: it waits for one.
    @MainActor
    func launchList(_ server: StubServer, _ url: URL, groups: String, todos: String,
                    softwareKeyboard: Bool = false, textSize: UIContentSizeCategory? = nil) -> XCUIApplication {
        server.stub("GET", "/groups", .init(status: 200, body: groups))
        server.stub("GET", "/todos", .init(status: 200, body: todos))
        let app = launchApp(apiBaseURL: url, softwareKeyboard: softwareKeyboard, textSize: textSize)
        XCTAssertTrue(todoTitleRows(app).firstMatch.waitForExistence(timeout: 10), "list did not load")
        return app
    }

    /// Launches the app with these lists and the on-screen keyboard.
    @MainActor
    func launchForEditing(_ server: StubServer, _ url: URL, groups: String, todos: String) -> XCUIApplication {
        launchList(server, url, groups: groups, todos: todos, softwareKeyboard: true)
    }

    /// Launches the app with the default lists of spec 21. Every item can be deleted.
    /// A test that needs another answer stubs it again after the launch.
    @MainActor
    func launchGroceries(_ server: StubServer, _ url: URL, softwareKeyboard: Bool = false,
                         textSize: UIContentSizeCategory? = nil) -> XCUIApplication {
        let groups = [1: #"{"id":1,"name":"Groceries"}"#, 2: #"{"id":2,"name":"Home"}"#]
        let todos = [
            1: #"{"id":1,"title":"Buy milk","done":false,"groupId":1}"#,
            2: #"{"id":2,"title":"Buy bread","done":false,"groupId":1}"#,
            3: #"{"id":3,"title":"Eggs","done":true,"groupId":1}"#,
            4: #"{"id":4,"title":"Call mom","done":false,"groupId":null}"#,
        ]
        for (path, items) in [("groups", groups), ("todos", todos)] {
            for (id, item) in items {
                server.stub("DELETE", "/\(path)/\(id)", .init(status: 200, body: item))
            }
        }
        func list(_ items: [Int: String]) -> String {
            "[\(items.sorted { $0.key < $1.key }.map(\.value).joined(separator: ","))]"
        }
        return launchList(server, url, groups: list(groups), todos: list(todos),
                          softwareKeyboard: softwareKeyboard, textSize: textSize)
    }

    /// Launches the app with the default lists of spec 27: 1 of 5 tasks done, in 3 groups.
    /// `sixthTask` comes after the 5 tasks.
    @MainActor
    func launchShare(_ server: StubServer, _ url: URL, sixthTask: String? = nil, softwareKeyboard: Bool = false,
                     textSize: UIContentSizeCategory? = nil) -> XCUIApplication {
        let groups = #"[{"id":1,"name":"Groceries"},{"id":2,"name":"Work"},{"id":3,"name":"Home"}]"#
        let todos = """
            [{"id":1,"title":"Buy milk","done":false,"groupId":1},
             {"id":2,"title":"Buy bread","done":false,"groupId":1},
             {"id":3,"title":"Eggs","done":true,"groupId":1},
             {"id":4,"title":"Call mom","done":false,"groupId":null},
             {"id":5,"title":"Email boss","done":false,"groupId":2}\(sixthTask.map { ",\($0)" } ?? "")]
            """
        return launchList(server, url, groups: groups, todos: todos,
                          softwareKeyboard: softwareKeyboard, textSize: textSize)
    }

    /// Waits until the progress line has this value, such as "20%, 1 of 5 tasks done".
    @MainActor
    func assertProgress(_ app: XCUIApplication, _ value: String, _ message: String = "",
                        file: StaticString = #filePath, line: UInt = #line) {
        let wanted = app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier == 'progress-line' AND value == %@", value)).firstMatch
        if wanted.waitForExistence(timeout: 10) { return }
        let shown = element(app, "progress-line")
        let actual = shown.exists ? "'\(shown.value as? String ?? "")'" : "missing"
        XCTFail("the progress line is \(actual), not '\(value)' \(message)", file: file, line: line)
    }

    /// The colour of the progress line's bar at `x`, half-way up. The bar is the lowest 6 points of `line`.
    @MainActor
    func assertBar(_ app: XCUIApplication, _ line: CGRect, atX x: CGFloat, is hex: UInt32, _ message: String,
                   file: StaticString = #filePath, at sourceLine: UInt = #line) {
        assertColor(app, at: CGPoint(x: x, y: line.maxY - 3), is: hex, message, file: file, line: sourceLine)
    }

    /// The bar ends `line` and is 6 high: the pixels at `x` with the colour `hex`, from 12 above its top to 6 below
    /// its bottom.
    @MainActor
    func assertBarIsSixHigh(_ app: XCUIApplication, _ line: CGRect, atX x: CGFloat, in hex: UInt32, _ message: String,
                            file: StaticString = #filePath, at sourceLine: UInt = #line) {
        let height: CGFloat = 24
        let column = colors(app, in: CGRect(x: x, y: line.maxY - 18, width: 0, height: height))
        XCTAssertEqual(CGFloat(pixelCount(hex, in: column)) * height / CGFloat(column.count), 6, accuracy: 0.5,
                       "height of the bar: \(message)", file: file, line: sourceLine)
    }

    /// Taps the pencil with this label and returns the edit field it opens, once that has the keyboard focus.
    @MainActor
    func openEdit(_ app: XCUIApplication, _ pencilLabel: String) -> XCUIElement {
        let pencil = app.buttons.matching(NSPredicate(format: "label == %@", pencilLabel)).firstMatch
        XCTAssertTrue(pencil.waitForExistence(timeout: 10), "no pencil called \(pencilLabel)")
        pencil.tap()
        let field = app.textFields["edit-field"]
        XCTAssertTrue(field.waitForExistence(timeout: 5), "\(pencilLabel) opened no field")
        let focused = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "hasKeyboardFocus == true"), object: field)
        XCTAssertEqual(XCTWaiter().wait(for: [focused], timeout: 5), .completed,
                       "\(pencilLabel) opened a field without the focus")
        return field
    }

    /// Replaces the whole text of the open edit field by typing.
    @MainActor
    func replaceEditText(_ app: XCUIApplication, with text: String) {
        let field = app.textFields["edit-field"]
        if field.value(forKey: "hasKeyboardFocus") as? Bool != true {
            // The right edge, so that the caret lands behind the text.
            field.coordinate(withNormalizedOffset: CGVector(dx: 0.97, dy: 0.5)).tap()
        }
        let current = field.value as? String ?? ""
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: current.count) + text)
    }

    /// Taps the trash of the group called `name` and returns the question, once it shows with its title.
    @MainActor
    func openQuestion(_ app: XCUIApplication, _ name: String) -> XCUIElement {
        app.buttons["Delete \(name)"].tap()
        let question = app.alerts["Delete \"\(name)\"?"]
        XCTAssertTrue(question.waitForExistence(timeout: 5), "no question about \(name)")
        return question
    }

    /// Answers the question about 'Groceries' (group 1) with 'Delete group' and waits until the group is gone.
    @MainActor
    func confirmGroceriesDelete(_ app: XCUIApplication, _ question: XCUIElement) {
        question.buttons["Delete group"].tap()
        XCTAssertTrue(question.waitForNonExistence(timeout: 5), "the question stays")
        XCTAssertTrue(heading(app, 1).waitForNonExistence(timeout: 10), "Groceries stays")
    }

    /// No edit field is open, and `text` shows as a title or a heading.
    @MainActor
    func assertEditClosed(_ app: XCUIApplication, showing text: String, timeout: TimeInterval = 10) {
        XCTAssertTrue(element(app, "edit-field").waitForNonExistence(timeout: timeout), "the field is still open")
        XCTAssertTrue(staticText(app, text).waitForExistence(timeout: 5), "'\(text)' does not show")
    }

    /// The group headings and task titles in the order they show.
    @MainActor
    func textsTopToBottom(_ app: XCUIApplication) -> [String] {
        app.staticTexts
            .matching(NSPredicate(format: "identifier BEGINSWITH 'todo-title-' OR identifier BEGINSWITH 'group-heading-'"))
            .allElementsBoundByIndex
            .sorted { $0.frame.minY < $1.frame.minY }
            .map(\.label)
    }

    /// Types `text` into the empty field with this identifier.
    @MainActor
    func type(_ app: XCUIApplication, _ text: String, into identifier: String) {
        let field = app.textFields[identifier]
        field.tap()
        field.typeText(text)
        XCTAssertEqual(field.value as? String, text)
    }

    /// Taps `field` and deletes its current text.
    @MainActor
    func clearText(_ field: XCUIElement) {
        field.tap()
        let current = field.value as? String ?? ""
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: current.count))
    }

    /// Dismisses the software keyboard by submitting the focused field.
    @MainActor
    func dismissKeyboard(_ app: XCUIApplication) {
        guard app.keyboards.count > 0 else { return }
        app.typeText("\n")
        let gone = NSPredicate(format: "count == 0")
        let exp = XCTNSPredicateExpectation(predicate: gone, object: app.keyboards)
        _ = XCTWaiter().wait(for: [exp], timeout: 5)
    }

    /// The top of the on-screen keyboard, or of the bar above it if there is one.
    @MainActor
    func keyboardTop(_ app: XCUIApplication) -> CGFloat {
        // The keys alone are `app.keyboards`; the bar with suggestions above them covers the list too.
        let bar = element(app, "SystemInputAssistantView").firstMatch
        return bar.exists ? bar.frame.minY : app.keyboards.firstMatch.frame.minY
    }

    /// Opens the Group picker and returns its options, top to bottom, once the menu can be tapped.
    @MainActor
    func openGroupPicker(_ app: XCUIApplication) -> [XCUIElement] {
        let picker = app.buttons["group-picker"]
        XCTAssertTrue(picker.waitForExistence(timeout: 10), "group picker missing")
        picker.tap()
        let options = groupPickerOptions(app)
        let open = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "isHittable == true"), object: options.firstMatch)
        XCTAssertEqual(XCTWaiter().wait(for: [open], timeout: 5), .completed, "group menu did not open")
        return options.allElementsBoundByIndex.sorted { $0.frame.minY < $1.frame.minY }
    }

    /// Picks the topmost option called `name` and waits until the menu is closed and the picker shows it.
    @MainActor
    func pickGroup(_ app: XCUIApplication, _ name: String) {
        guard let option = openGroupPicker(app).first(where: { $0.label == name }) else {
            return XCTFail("no group option called \(name)")
        }
        option.tap()
        waitForGroupMenuToClose(app)
        let shown = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "label == %@", "Group, \(name)"), object: app.buttons["group-picker"])
        XCTAssertEqual(XCTWaiter().wait(for: [shown], timeout: 5), .completed, "picker does not show \(name)")
    }

    /// The option labels, top to bottom. Leaves the choice as it was.
    @MainActor
    func pickerOptions(_ app: XCUIApplication) -> [String] {
        let labels = openGroupPicker(app).map(\.label)
        // The left margin: outside the menu, and not on a task row.
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.02, dy: 0.5)).tap()
        waitForGroupMenuToClose(app)
        return labels
    }

    /// The choice shown on the closed picker, whose label is "Group, <choice>".
    @MainActor
    func pickedGroup(_ app: XCUIApplication) -> String {
        let label = app.buttons["group-picker"].label
        let prefix = "Group, "
        XCTAssertTrue(label.hasPrefix(prefix), "unexpected picker label \(label)")
        return String(label.dropFirst(prefix.count))
    }

    @MainActor
    func waitForGroupMenuToClose(_ app: XCUIApplication) {
        let closed = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "count == 0"), object: groupPickerOptions(app))
        XCTAssertEqual(XCTWaiter().wait(for: [closed], timeout: 5), .completed, "group menu did not close")
    }

    /// An open menu is a collection view of buttons. So is the task list: its pencils, trash buttons,
    /// Save and × are left out by their identifiers.
    @MainActor
    private func groupPickerOptions(_ app: XCUIApplication) -> XCUIElementQuery {
        app.collectionViews.buttons.matching(NSPredicate(
            format: "NOT (identifier BEGINSWITH 'edit-' OR identifier BEGINSWITH 'rename-group-' "
                + "OR identifier BEGINSWITH 'delete-')"))
    }
}
