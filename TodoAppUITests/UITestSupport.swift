import XCTest

extension XCTestCase {
    /// Launches the app with `API_BASE_URL` pointing at `apiBaseURL`.
    @MainActor
    func launchApp(apiBaseURL: URL) -> XCUIApplication {
        let app = XCUIApplication()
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

    /// The bodies of the POST requests to `path`, oldest first.
    @MainActor
    func postBodies(_ server: StubServer, _ path: String) -> [String] {
        server.recordedRequests
            .filter { $0.method == "POST" && $0.path == path }
            .map { String(decoding: $0.body, as: UTF8.self) }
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

    /// An open menu is a collection view of buttons; the task list holds no buttons.
    @MainActor
    private func groupPickerOptions(_ app: XCUIApplication) -> XCUIElementQuery {
        app.collectionViews.buttons
    }
}
