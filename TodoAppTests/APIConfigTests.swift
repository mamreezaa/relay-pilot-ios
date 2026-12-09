import XCTest
#if canImport(UIKit)
@testable import TodoApp
#endif

final class APIConfigTests: XCTestCase {
    func testAC21DefaultBaseURLBuildsLocalhost8090Todos() {
        let url = APIConfig.baseURL(environment: [:])
        XCTAssertEqual(url.absoluteString, "http://localhost:8090")
        XCTAssertEqual(url.appending(path: "todos").absoluteString, "http://localhost:8090/todos")
    }

    func testAC21APIBaseURLOverridesDefault() {
        let url = APIConfig.baseURL(environment: ["API_BASE_URL": "http://127.0.0.1:5555"])
        XCTAssertEqual(url.absoluteString, "http://127.0.0.1:5555")
        XCTAssertEqual(url.appending(path: "todos").absoluteString, "http://127.0.0.1:5555/todos")
    }

    func testAC21TrailingSlashBaseURLStillBuildsSingleSlashTodos() {
        let url = APIConfig.baseURL(environment: ["API_BASE_URL": "http://127.0.0.1:5555/"])
        XCTAssertEqual(url.appending(path: "todos").absoluteString, "http://127.0.0.1:5555/todos")
    }

    func testAC21EmptyOrInvalidAPIBaseURLFallsBackToDefault() {
        for value in ["", "not a url", "ftp://x"] {
            let url = APIConfig.baseURL(environment: ["API_BASE_URL": value])
            XCTAssertEqual(url.absoluteString, "http://localhost:8090", "value: \(value)")
        }
    }
}
