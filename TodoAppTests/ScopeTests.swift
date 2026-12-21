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
            client.deleteTodoRequest(id: 1),
            client.deleteGroupRequest(id: 1),
        ].map { "\($0.httpMethod ?? "") \($0.url?.path ?? "")" }
        XCTAssertEqual(built, [
            "GET /todos", "POST /todos", "POST /todos/1/complete", "PATCH /todos/1", "PATCH /groups/1",
            "DELETE /todos/1", "DELETE /groups/1",
        ])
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

    /// The progress line changes at once and in silence.
    func testAC247AppSourcesAnnounceAndAnimateNothing() throws {
        let dir = RepoRoot.url.appending(path: "TodoApp")
        let files = try FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "swift" }
        XCTAssertFalse(files.isEmpty, "no app sources found")
        let banned = [
            ".animation", "withAnimation", ".updatesFrequently", "AccessibilityNotification", "UIAccessibility.post",
        ]
        for file in files {
            let text = try String(contentsOf: file, encoding: .utf8)
            for token in banned {
                XCTAssertFalse(text.contains(token), "\(file.lastPathComponent) contains \(token)")
            }
        }
    }

    func testAC258ProjectHasNoPackages() throws {
        let text = try String(contentsOf: RepoRoot.url.appending(path: "project.yml"), encoding: .utf8)
        for key in ["packages:", "package:"] {
            XCTAssertFalse(text.contains(key), "project.yml contains \(key)")
        }
    }

    /// A test on the screen can't read a button's role.
    func testAC195AlertDeclaresCancelAndDestructiveRoles() throws {
        let file = RepoRoot.url.appending(path: "TodoApp/GroupQuestionAlert.swift")
        let text = try String(contentsOf: file, encoding: .utf8)
        for role in ["role: .cancel", "role: .destructive"] {
            XCTAssertEqual(text.components(separatedBy: role).count - 1, 1, "number of '\(role)'")
        }
    }
}
