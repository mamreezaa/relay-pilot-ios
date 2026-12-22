import Foundation

/// How many of the loaded tasks are done. There is no progress without tasks.
struct TaskProgress: Equatable {
    let done: Int
    let total: Int

    init?(_ todos: [Todo]) {
        guard !todos.isEmpty else { return nil }
        done = todos.count { $0.done }
        total = todos.count
    }

    /// Rounded down, so 100 means that every task is done.
    var percent: Int { done * 100 / total }
}
