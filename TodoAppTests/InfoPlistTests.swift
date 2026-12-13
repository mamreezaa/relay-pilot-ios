import XCTest

final class InfoPlistTests: XCTestCase {
    func testAC21InfoPlistAllowsLocalNetworking() {
        let ats = Bundle.main.object(forInfoDictionaryKey: "NSAppTransportSecurity") as? [String: Any]
        XCTAssertEqual(ats?["NSAllowsLocalNetworking"] as? Bool, true)
    }
}
