import Foundation

enum APIConfig {
    static let defaultBaseURL = URL(string: "http://localhost:8090")!

    static func baseURL(environment: [String: String]) -> URL {
        guard let raw = environment["API_BASE_URL"],
              let url = URL(string: raw),
              let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https",
              let host = url.host, !host.isEmpty
        else { return defaultBaseURL }
        return url
    }
}
