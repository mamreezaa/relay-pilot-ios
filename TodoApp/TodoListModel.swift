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
}
