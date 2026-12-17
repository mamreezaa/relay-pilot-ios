import XCTest

final class InfoPlistTests: XCTestCase {
    func testAC21InfoPlistAllowsLocalNetworking() {
        let ats = Bundle.main.object(forInfoDictionaryKey: "NSAppTransportSecurity") as? [String: Any]
        XCTAssertEqual(ats?["NSAllowsLocalNetworking"] as? Bool, true)
    }

    func testAC156AppAlwaysUsesTheLightLook() {
        XCTAssertEqual(Bundle.main.object(forInfoDictionaryKey: "UIUserInterfaceStyle") as? String, "Light")
    }
}
