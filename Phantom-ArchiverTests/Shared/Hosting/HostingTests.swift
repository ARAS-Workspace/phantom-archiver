import SwiftUI
import XCTest
@testable import PhantomArchiver

/// What the SwiftUI tests stand on, held on every macOS they run on: a view drawn without a window draws the same
/// bytes for the same state, follows the color scheme it is given and a live language switch, and Return and Esc
/// reach the SwiftUI buttons marked for them in a window no one sees. The language managers save to one suite of the
/// class's own, emptied before and after each test.
@MainActor
final class HostingTests: XCTestCase {
    private let suiteName = "Phantom-ArchiverTests-HostingTests"
    private var defaults: UserDefaults!

    override func setUpWithError() throws {
        defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defaults.removePersistentDomain(forName: suiteName)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suiteName)
        defaults = nil
    }

    private func manager(_ language: LocalizationManager.Language) -> LocalizationManager {
        LocalizationManager(defaults: defaults, environment: [DebugVariable.language.rawValue: language.rawValue])
    }

    private struct Title: View {
        @Environment(LocalizationManager.self) private var loc
        var body: some View {
            Text(loc.t("prefs_title")).padding(8)
        }
    }

    func testTheSameStateDrawsTheSameBytes() throws {
        let english = manager(.en)
        let first = try Hosting.image(Title().environment(english))
        let second = try Hosting.image(Title().environment(english))
        assertSameImage(second, first, "a second hosting view of the same state")
        XCTAssertFalse(Hosting.same(try Hosting.image(Title().environment(manager(.tr))), first), "the languages draw alike")
    }

    func testTheColorSchemeIsTheOneGiven() throws {
        let english = manager(.en)
        let light = try Hosting.image(Title().environment(english), scheme: .light)
        let dark = try Hosting.image(Title().environment(english), scheme: .dark)
        XCTAssertFalse(Hosting.same(light, dark), "light and dark draw alike")
    }

    /// An AppKit view inside, as the archive tree will be, takes the scheme from the hosting view's appearance.
    func testAppKitPiecesInsideFollowTheSchemeGiven() throws {
        let light = try Hosting.image(Field(), scheme: .light)
        let dark = try Hosting.image(Field(), scheme: .dark)
        XCTAssertFalse(Hosting.same(light, dark), "an AppKit view inside draws alike in light and dark")
    }

    private struct Field: NSViewRepresentable {
        func makeNSView(context: Context) -> NSTextField { NSTextField(labelWithString: "AppKit") }
        func updateNSView(_ view: NSTextField, context: Context) {}
    }

    func testASwitchedLanguageDrawsAsIfChosenFirst() throws {
        for language in LocalizationManager.Language.allCases {
            let fresh = try Hosting.image(Title().environment(manager(language)))
            let switching = manager(language == .tr ? .en : .tr)
            let host = Hosting.view(Title().environment(switching))
            _ = try Hosting.image(of: host)
            switching.current = language
            assertSameImage(try Hosting.image(of: host), fresh, "switched to \(language)")
        }
    }

    func testReturnAndEscPressTheDefaultAndCancelButtons() {
        var pressed: [String] = []
        let buttons = HStack {
            Button(verbatim: "Cancel") { pressed.append("cancel") }.keyboardShortcut(.cancelAction)
            Button(verbatim: "OK") { pressed.append("ok") }.keyboardShortcut(.defaultAction)
        }
        let window = Hosting.unseenWindow(NSHostingController(rootView: buttons))
        defer { window.close() }
        XCTAssertTrue(Hosting.press(.return, in: window))
        XCTAssertTrue(Hosting.press(.escape, in: window))
        XCTAssertEqual(pressed, ["ok", "cancel"])
        XCTAssertEqual(window.alphaValue, 0)
    }
}

private extension Button where Label == Text {
    init(verbatim title: String, action: @escaping () -> Void) {
        self.init(action: action) { Text(verbatim: title) }
    }
}
