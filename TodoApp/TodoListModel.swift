import Foundation
import Observation

@MainActor
@Observable
final class TodoListModel {
    enum State: Equatable {
        case loading
        case loaded([Todo])
        case serverDown
    }

    private(set) var state: State = .loading
    var draft: String = "" {
        didSet { if draft != oldValue { addError = nil } }
    }
    private(set) var addError: String? = nil
    private let client: APIClient
    private var hasLoaded = false

    init(client: APIClient) {
        self.client = client
    }

    func loadOnLaunch() async {
        guard !hasLoaded else { return }
        hasLoaded = true
        do {
            state = .loaded(try await client.fetchTodos())
        } catch {
            state = .serverDown
        }
    }

    func add() async {
        guard case .loaded = state else { return }
        let title = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return }
        do {
            let created = try await client.createTodo(title: title)
            guard case .loaded(let current) = state else { return }
            state = .loaded(current + [created])
            draft = ""
            addError = nil
        } catch APIError.rejected(let message) {
            addError = message
        } catch {
            state = .serverDown
        }
    }
}
