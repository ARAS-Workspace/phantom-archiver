import XCTest

/// What the built app declares in its Info.plist, which the build writes from project.yml.
final class AppBundleTests: XCTestCase {
    /// macOS 15.0 is the oldest system the app opens on; a Mac on macOS 13 or 14 stays with the earlier releases.
    func testTheAppOpensOnMacOS15AndLater() {
        XCTAssertEqual(Bundle.main.object(forInfoDictionaryKey: "LSMinimumSystemVersion") as? String, "15.0")
    }
}
