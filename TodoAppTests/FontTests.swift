import CoreText
import XCTest
@testable import TodoApp

final class FontTests: XCTestCase {
    func testAC161EveryInterFontInInfoPlistLoads() throws {
        let files = try XCTUnwrap(Bundle.main.object(forInfoDictionaryKey: "UIAppFonts") as? [String])
        XCTAssertEqual(
            files.sorted(),
            ["Inter-Bold.ttf", "Inter-Medium.ttf", "Inter-Regular.ttf", "Inter-SemiBold.ttf"]
        )
        for file in files {
            let url = try XCTUnwrap(Bundle.main.url(forResource: file, withExtension: nil), "\(file) is not in the app")
            let descriptors = try XCTUnwrap(
                CTFontManagerCreateFontDescriptorsFromURL(url as CFURL) as? [CTFontDescriptor], file
            )
            XCTAssertEqual(descriptors.count, 1, file)
            let descriptor = try XCTUnwrap(descriptors.first, file)
            XCTAssertEqual(CTFontDescriptorCopyAttribute(descriptor, kCTFontFamilyNameAttribute) as? String, "Inter", file)
            let name = try XCTUnwrap(CTFontDescriptorCopyAttribute(descriptor, kCTFontNameAttribute) as? String, file)
            XCTAssertNotNil(UIFont(name: name, size: 17), "\(name) is not registered")
        }
        XCTAssertNotNil(Bundle.main.url(forResource: "LICENSE.txt", withExtension: nil), "the font licence is not in the app")
    }

    func testAC161EveryThemeFontIsInter() {
        for font in Theme.Fonts.all {
            XCTAssertEqual(font.uiFont.familyName, "Inter", font.name)
            XCTAssertEqual(font.uiFont.fontName, font.name)
        }
    }
}
