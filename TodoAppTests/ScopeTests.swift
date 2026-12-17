import XCTest
@testable import TodoApp

final class ScopeTests: XCTestCase {
    func testAC37AppSourcesDeclareNoOutOfScopeControls() throws {
        let dir = RepoRoot.url.appending(path: "TodoApp")
        let files = try FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "swift" }
        XCTAssertFalse(files.isEmpty, "no app sources found")
        let banned = [
            ".swipeActions", ".onDelete", ".onMove", "EditButton", "ShareLink",
            ".contextMenu", ".toolbar", ".refreshable", "DatePicker",
        ]
        for file in files {
            let text = try String(contentsOf: file, encoding: .utf8)
            for token in banned {
                XCTAssertFalse(text.contains(token), "\(file.lastPathComponent) contains \(token)")
            }
        }
    }

    func testAC37ClientOffersOnlyListCreateComplete() throws {
        let client = APIClient(baseURL: URL(string: "http://localhost:8080")!)
        let built = [
            client.listTodosRequest(),
            client.createTodoRequest(title: "x"),
            client.completeTodoRequest(id: 1),
            client.editTodoRequest(id: 1, title: "x"),
            client.renameGroupRequest(id: 1, name: "x"),
        ].map { "\($0.httpMethod ?? "") \($0.url?.path ?? "")" }
        XCTAssertEqual(built, [
            "GET /todos", "POST /todos", "POST /todos/1/complete", "PATCH /todos/1", "PATCH /groups/1",
        ])

        let source = try String(contentsOf: RepoRoot.url.appending(path: "TodoApp/APIClient.swift"), encoding: .utf8)
        XCTAssertFalse(source.contains("\"DELETE\""))
    }

    func testAC41AppSourcesUseNoSearchableOrToolbar() throws {
        let dir = RepoRoot.url.appending(path: "TodoApp")
        let files = try FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "swift" }
        XCTAssertFalse(files.isEmpty, "no app sources found")
        for file in files {
            let text = try String(contentsOf: file, encoding: .utf8)
            XCTAssertFalse(text.contains(".searchable"), "\(file.lastPathComponent) contains .searchable")
            XCTAssertFalse(text.contains(".toolbar"), "\(file.lastPathComponent) contains .toolbar")
        }
        XCTAssertEqual(Copy.searchPlaceholder, "Search tasks")
        XCTAssertEqual(Copy.noMatch, "No tasks match your search.")
    }
}
