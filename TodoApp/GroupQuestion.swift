import Foundation

/// The open question before a group with tasks is deleted. `taskCount` also counts tasks hidden by a search.
struct GroupQuestion: Equatable {
    let groupID: Int
    let name: String
    let taskCount: Int
}
