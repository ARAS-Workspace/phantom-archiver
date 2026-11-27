import SwiftUI
import XCTest
@testable import PhantomArchiver

/// A measurement of the platform, not of the app: a SwiftUI title and toolbar reach the AppKit window that hosts them
/// (NSHostingController.sceneBridgingOptions) and follow a language switch, on the macOS the tests run on: 26 in CI, 27
/// locally. HostWindow's windows do not use it: they build their title and toolbar in AppKit and renew them on
/// LocalizationManager.didChange, and their hosting controllers bridge nothing. Moving the windows to a SwiftUI title or
/// toolbar would reopen that choice, and this is what it would rest on.
/// The language managers save to one suite of the class's own, emptied before and after each test.
@MainActor
final class SceneBridgingTests: XCTestCase {
    private let suiteName = "Phantom-ArchiverTests-SceneBridgingTests"
    private var defaults: UserDefaults!
    private var window: NSWindow?

    override func setUpWithError() throws {
        defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defaults.removePersistentDomain(forName: suiteName)
    }

    override func tearDown() {
        window?.close()
        window = nil
        defaults.removePersistentDomain(forName: suiteName)
        defaults = nil
    }

    /// A title, a subtitle and one toolbar item, each in the language of the manager the view is given.
    private struct Bridged: View {
        @Environment(LocalizationManager.self) private var loc
        var body: some View {
            Color.clear.frame(width: 320, height: 200)
                .navigationTitle(loc.t("prefs_title"))
                .navigationSubtitle(loc.t("toolbar_test"))
                .toolbar {
                    ToolbarItem {
                        Button {} label: { Label(loc.t("extract"), systemImage: "arrow.up.bin") }
                    }
                }
        }
    }

    private func text(_ key: String, in language: LocalizationManager.Language) throws -> String {
        let url = try XCTUnwrap(Bundle.main.url(forResource: language.rawValue, withExtension: "json", subdirectory: "translations"))
        return try XCTUnwrap(JSONDecoder().decode([String: String].self, from: Data(contentsOf: url))[key], key)
    }

    /// An unseen window hosting Bridged with `options`, in English, and the manager to switch.
    private func show(_ options: NSHostingSceneBridgingOptions) -> (NSWindow, LocalizationManager) {
        let english = LocalizationManager(defaults: defaults, environment: [DebugVariable.language.name: "en"])
        let content = NSHostingController(rootView: Bridged().environment(english))
        content.sceneBridgingOptions = options
        let window = Hosting.unseenWindow(content)
        self.window = window
        return (window, english)
    }

    private func labels(_ window: NSWindow) -> [String] { window.toolbar?.items.map(\.label) ?? [] }

    func testTheTitleAndSubtitleReachTheWindowAndFollowTheLanguage() throws {
        let (window, manager) = show(.title)
        let english = try text("prefs_title", in: .en), turkish = try text("prefs_title", in: .tr)
        XCTAssertTrue(Hosting.eventually { window.title == english }, window.title)
        XCTAssertEqual(window.subtitle, try text("toolbar_test", in: .en))
        manager.current = .tr
        XCTAssertTrue(Hosting.eventually { window.title == turkish }, window.title)
        XCTAssertEqual(window.subtitle, try text("toolbar_test", in: .tr))
    }

    func testToolbarItemLabelsReachTheWindowAndFollowTheLanguage() throws {
        let (window, manager) = show(.toolbars)
        let english = try text("extract", in: .en), turkish = try text("extract", in: .tr)
        XCTAssertTrue(Hosting.eventually { labels(window) == [english] }, "\(labels(window))")
        manager.current = .tr
        XCTAssertTrue(Hosting.eventually { labels(window) == [turkish] }, "\(labels(window))")
        // A toolbar the user could rearrange would save its arrangement in the app's own defaults
        XCTAssertEqual(window.toolbar?.autosavesConfiguration, false)
    }
}
