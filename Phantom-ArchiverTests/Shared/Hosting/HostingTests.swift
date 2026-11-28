import SwiftUI
import XCTest
@testable import PhantomArchiver

/// What the SwiftUI tests stand on, held on every macOS they run on: a view drawn without a window draws the same
/// bytes for the same state, follows the color scheme it is given and a live language switch, and Return and Esc
/// reach the SwiftUI buttons marked for them in a window no one sees, whose own controls are pressed and read through
/// accessibility. The language managers save to one suite of the class's own, emptied before and after each test.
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
        LocalizationManager(defaults: defaults, environment: [DebugVariable.language.name: language.code])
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

    /// A view that draws differently on every pass gives no image: no two passes agree, so a comparison of it would
    /// compare a state still changing. The last pass was given as the image.
    func testAViewThatNeverSettlesGivesNoImage() {
        let view = EveryPassAnother(frame: CGRect(x: 0, y: 0, width: 10, height: 10))
        XCTAssertThrowsError(try Hosting.image(of: view, size: view.frame.size)) { XCTAssertTrue($0 is Hosting.Unsettled, "\($0)") }
        XCTAssertNoThrow(try Hosting.image(of: NSView(frame: view.frame), size: view.frame.size))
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
        for language in loc.languages {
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

    /// Once its accessibility tree is woken, SwiftUI's own controls are pressed and read as VoiceOver would: a checkbox
    /// and a button take a press, a shut checkbox refuses it and reads as shut, and a menu picker shows the choice its
    /// form row names. The form reads the model in a view's body, as the app's views do: built once as a value around a
    /// local @Bindable, macOS 26 never drew it again, and its checkbox read 0 after the press, to VoiceOver too.
    func testSwiftUIsOwnControlsArePressedAndReadThroughAccessibility() {
        let controls = Controls()
        let window = Hosting.unseenWindow(NSHostingController(rootView: ControlsForm(controls: controls)))
        defer { window.close() }
        XCTAssertTrue(Hosting.wakeAccessibility(of: window), "SwiftUI built no accessibility tree")
        XCTAssertTrue(Hosting.press("On", in: window))
        XCTAssertTrue(Hosting.press("Press", in: window))
        XCTAssertFalse(Hosting.press("Shut", in: window))
        XCTAssertEqual([controls.on, controls.shut], [true, false])
        XCTAssertEqual(controls.pressed, 1)
        XCTAssertEqual(Hosting.isOpen("On", in: window), true)
        XCTAssertEqual(Hosting.isOpen("Shut", in: window), false)
        XCTAssertEqual(Hosting.value("On", in: window), "1")
        XCTAssertEqual(Hosting.value("Choice", in: window), "B")
        controls.choice = 0
        Hosting.spin(0.1)
        XCTAssertEqual(Hosting.value("Choice", in: window), "A")
        XCTAssertNil(Hosting.control("Missing", in: window))
    }
}

/// The accessibility test's form, reading its controls in its body.
private struct ControlsForm: View {
    @Bindable var controls: Controls

    var body: some View {
        Form {
            Toggle(isOn: $controls.on) { Text(verbatim: "On") }
            Toggle(isOn: $controls.shut) { Text(verbatim: "Shut") }.disabled(true)
            Button(verbatim: "Press") { controls.pressed += 1 }
            Picker(selection: $controls.choice) {
                Text(verbatim: "A").tag(0)
                Text(verbatim: "B").tag(1)
            } label: { Text(verbatim: "Choice") }
            .pickerStyle(.menu)
        }
        .formStyle(.columns)
    }
}

/// What the controls of the accessibility test write to.
@Observable
private final class Controls {
    var on = false
    var shut = false
    var choice = 1
    var pressed = 0
}

private extension Button where Label == Text {
    init(verbatim title: String, action: @escaping () -> Void) {
        self.init(action: action) { Text(verbatim: title) }
    }
}

/// A view that draws a shade of its own on every pass.
private final class EveryPassAnother: NSView {
    private var passes = 0

    override func draw(_ dirtyRect: NSRect) {
        passes += 1
        NSColor(white: CGFloat(passes % 200) / 200, alpha: 1).setFill()
        bounds.fill()
    }
}
