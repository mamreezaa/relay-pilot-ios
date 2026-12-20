import ImageIO
import XCTest

final class AppIconTests: XCTestCase {
    private let catalog = RepoRoot.url.appending(path: "TodoApp/Assets.xcassets")
    private var iconSet: URL { catalog.appending(path: "AppIcon.appiconset") }

    /// The `images` array of the icon set's `Contents.json`.
    private func imageEntries() throws -> [[String: Any]] {
        let data = try Data(contentsOf: iconSet.appending(path: "Contents.json"))
        let contents = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        return try XCTUnwrap(contents["images"] as? [[String: Any]])
    }

    /// Names in `folder`, sorted, without hidden files such as .DS_Store.
    private func names(in folder: URL) throws -> [String] {
        try FileManager.default
            .contentsOfDirectory(at: folder, includingPropertiesForKeys: nil, options: .skipsHiddenFiles)
            .map(\.lastPathComponent)
            .sorted()
    }

    /// The pixels of `image` drawn into an sRGB context: 4 bytes each (RGBX), top row first.
    private func sRGBPixels(of image: CGImage) throws -> [UInt8] {
        let space = try XCTUnwrap(CGColorSpace(name: CGColorSpace.sRGB))
        let context = try XCTUnwrap(CGContext(
            data: nil, width: image.width, height: image.height, bitsPerComponent: 8,
            bytesPerRow: image.width * 4, space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        let data = try XCTUnwrap(context.data)
        return Array(UnsafeRawBufferPointer(start: data, count: image.width * image.height * 4))
    }

    func testAC215BuiltAppNamesItsIcon() {
        let icons = Bundle.main.object(forInfoDictionaryKey: "CFBundleIcons") as? [String: Any]
        let primary = icons?["CFBundlePrimaryIcon"] as? [String: Any]
        XCTAssertEqual(primary?["CFBundleIconName"] as? String, "AppIcon")
    }

    func testAC217IconImageIsTheMarkWithoutTransparency() throws {
        let entries = try imageEntries()
        XCTAssertEqual(entries.count, 1, "number of entries in images")
        let filenames = entries.compactMap { $0["filename"] as? String }
        XCTAssertEqual(filenames.count, 1, "number of entries with a filename")
        let filename = try XCTUnwrap(filenames.first)
        XCTAssertEqual(try names(in: iconSet).filter { $0 != "Contents.json" }, [filename])

        let source = try XCTUnwrap(CGImageSourceCreateWithURL(iconSet.appending(path: filename) as CFURL, nil))
        let image = try XCTUnwrap(CGImageSourceCreateImageAtIndex(source, 0, nil))
        XCTAssertEqual([image.width, image.height], [1024, 1024])
        // On a wrong size the pixels below would be out of range.
        guard image.width == 1024, image.height == 1024 else { return }
        XCTAssertTrue(
            [.none, .noneSkipFirst, .noneSkipLast].contains(image.alphaInfo),
            "the image has an alpha channel: alphaInfo \(image.alphaInfo.rawValue)")

        let pixels = try sRGBPixels(of: image)
        let blue = [0x2F, 0x5B, 0xEA], white = [0xFF, 0xFF, 0xFF]
        // y counts from the top.
        let expected: [(x: Int, y: Int, colour: [Int])] = [
            (0, 0, blue), (1023, 0, blue), (0, 1023, blue), (1023, 1023, blue), (512, 100, blue),
            (268, 536, white), (440, 708, white), (764, 336, white),
        ]
        for (x, y, colour) in expected {
            let start = (y * 1024 + x) * 4
            let found = pixels[start..<start + 3].map(Int.init)
            XCTAssertTrue(
                zip(found, colour).allSatisfy { abs($0 - $1) <= 5 },
                "pixel (\(x), \(y)) is \(found), expected \(colour)")
        }
    }

    func testAC218AppNameStaysTodoApp() {
        XCTAssertEqual(Bundle.main.object(forInfoDictionaryKey: "CFBundleName") as? String, "TodoApp")
        XCTAssertNil(Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName"))
    }

    func testAC228ProjectHasNoPackageOrBuildScript() throws {
        let text = try String(contentsOf: RepoRoot.url.appending(path: "project.yml"), encoding: .utf8)
        for banned in [
            "packages:", "package:", "preBuildScripts", "postCompileScripts", "postBuildScripts",
            "buildToolPlugins", "buildRules",
        ] {
            XCTAssertFalse(text.contains(banned), "project.yml contains \(banned)")
        }
    }

    func testAC231NoDarkOrTintedIconAndEmptyLaunchScreen() throws {
        let launchScreen = try XCTUnwrap(
            Bundle.main.object(forInfoDictionaryKey: "UILaunchScreen") as? [String: Any])
        XCTAssertTrue(launchScreen.isEmpty, "UILaunchScreen is not empty: \(launchScreen)")
        XCTAssertEqual(try names(in: catalog), ["AppIcon.appiconset", "Contents.json"])
        for entry in try imageEntries() {
            XCTAssertNil(entry["appearances"], "dark or tinted icon: \(entry)")
        }
    }
}
