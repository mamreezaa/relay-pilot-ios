import Foundation

struct Todo: Codable, Equatable, Identifiable, Sendable {
    let id: Int
    var title: String
    var done: Bool
    var groupId: Int? = nil
}
