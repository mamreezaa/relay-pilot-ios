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
}
