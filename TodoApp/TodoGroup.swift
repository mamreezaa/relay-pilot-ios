import Foundation

struct TodoGroup: Codable, Equatable, Identifiable, Sendable {
    let id: Int
    let name: String
}
