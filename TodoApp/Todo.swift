import Foundation

struct Todo: Codable, Equatable, Identifiable, Sendable {
    let id: Int
    let title: String
    let done: Bool
    var groupId: Int? = nil
}
