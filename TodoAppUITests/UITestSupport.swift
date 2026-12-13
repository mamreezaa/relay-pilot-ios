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
}
