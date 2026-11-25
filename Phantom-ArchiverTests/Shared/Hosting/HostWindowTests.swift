import SwiftUI
import XCTest
@testable import PhantomArchiver

/// HostWindow puts SwiftUI content into an AppKit window: it comes up unseen and centred, as a window, a sheet or after
/// a delay, follows its content's size, asks its model before closing, runs modally until the model finishes or the
/// user closes it, lets go of its model once closed, and takes its title from AppKit or from SwiftUI. The language
/// managers are the tests' own, over one suite of the class's own, so the app's language is left alone.
@MainActor
final class HostWindowTests: XCTestCase {
    private let suiteName = "Phantom-ArchiverTests-HostWindowTests"
    private var defaults: UserDefaults!
    private var opened: [HostWindow] = []

    override func setUpWithError() throws {
        defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defaults.removePersistentDomain(forName: suiteName)
    }

    override func tearDown() {
        for host in opened { host.dismiss() }
        opened = []
        defaults.removePersistentDomain(forName: suiteName)
        defaults = nil
    }

    private func manager(_ language: LocalizationManager.Language) -> LocalizationManager {
        LocalizationManager(defaults: defaults, environment: [DebugVariable.language.name: language.rawValue])
    }

    private func text(_ key: String, in language: LocalizationManager.Language) throws -> String {
        let url = try XCTUnwrap(Bundle.main.url(forResource: language.rawValue, withExtension: "json", subdirectory: "translations"))
        return try XCTUnwrap(JSONDecoder().decode([String: String].self, from: Data(contentsOf: url))[key], key)
    }

    /// A window for `model`, or a model of its own, closed after the test.
    private func make(_ model: TestModel? = nil, sizing: WindowSpec.Sizing = .fitContent,
                      style: NSWindow.StyleMask = [.titled, .closable]) -> Hosted<TestModel, TestView> {
        let spec = WindowSpec(chrome: .appKit(title: { _ in "Test" }), style: style, sizing: sizing)
        let host = Hosted(model: model ?? TestModel(), spec: spec) { TestView(model: $0) }
        opened.append(host)
        return host
    }

    /// A window that a sheet can go on, unseen.
    private func sheetHost() -> NSWindow {
        Hosting.unseenWindow(NSHostingController(rootView: Color.clear.frame(width: 320, height: 240)))
    }

    private func registered(_ host: HostWindow) -> Bool { HostWindow.registered.contains { $0 === host } }

    func testAWindowComesUpUnseenCentredAndRegisteredUntilItCloses() throws {
        let model = TestModel()
        let host = make(model)
        host.present(.window)
        let window = try XCTUnwrap(host.window)
        XCTAssertTrue(window.isVisible)
        XCTAssertEqual(window.alphaValue, 0)
        XCTAssertTrue(window.ignoresMouseEvents)
        let screen = try XCTUnwrap(window.screen ?? NSScreen.main).visibleFrame
        XCTAssertEqual(window.frame.midX, screen.midX, accuracy: 1, "the window is not centred")
        XCTAssertTrue(registered(host))
        host.close()
        XCTAssertFalse(registered(host))
        XCTAssertEqual(model.closed, 1)
    }

    func testAWindowFollowsItsContent() throws {
        let model = TestModel()
        let host = make(model)
        host.present(.window)
        let window = try XCTUnwrap(host.window), content = try XCTUnwrap(host.contentViewController?.view)
        XCTAssertTrue(Hosting.eventually { window.contentLayoutRect.size == content.fittingSize },
                      "\(window.contentLayoutRect.size) for \(content.fittingSize)")
        let before = window.contentLayoutRect.size
        model.text = "a much longer text than before, so that the content grows"
        let grown = Hosting.eventually {
            window.contentLayoutRect.size == content.fittingSize && window.contentLayoutRect.width > before.width
        }
        XCTAssertTrue(grown, "\(window.contentLayoutRect.size) for \(content.fittingSize)")

        let resizable = make(sizing: .resizable(min: NSSize(width: 300, height: 200), initial: NSSize(width: 480, height: 320)),
                             style: [.titled, .closable, .resizable])
        let other = try XCTUnwrap(resizable.window)
        XCTAssertTrue(other.styleMask.contains(.resizable))
        XCTAssertEqual(other.contentMinSize, NSSize(width: 300, height: 200))
        XCTAssertEqual(other.contentLayoutRect.size, NSSize(width: 480, height: 320))
    }

    func testWithoutTheVariableAHostedWindowIsSeen() throws {
        try withoutEnvironment([.unseen]) {
            let window = try XCTUnwrap(make().window)
            XCTAssertEqual(window.alphaValue, 1)
            XCTAssertFalse(window.ignoresMouseEvents)
        }
    }

    func testASheetGoesOnItsHostAndComesOff() throws {
        let parent = sheetHost()
        defer { parent.close() }
        let host = make()
        host.present(.sheet(on: parent))
        let window = try XCTUnwrap(host.window)
        XCTAssertTrue(parent.attachedSheet === window)
        XCTAssertEqual(window.alphaValue, 0)
        host.dismiss()
        XCTAssertTrue(Hosting.eventually { parent.attachedSheet == nil })
        XCTAssertFalse(registered(host))
    }

    func testADelayedWindowNeverShowsForAnInstantOperation() throws {
        let host = make()
        host.present(.delayed(0.3, host: nil))
        host.dismiss()
        Hosting.spin(0.6)
        XCTAssertEqual(host.presentations, 0)
        XCTAssertFalse(try XCTUnwrap(host.window).isVisible)
    }

    /// Once the delay passes, a window of its own, or a sheet when its host is up.
    func testADelayedWindowShowsOnceTheDelayPasses() throws {
        let host = make()
        let presented = Date()
        host.present(.delayed(0.3, host: nil))
        XCTAssertEqual(host.presentations, 0)
        XCTAssertTrue(Hosting.eventually { host.presentations == 1 })
        XCTAssertGreaterThanOrEqual(Date().timeIntervalSince(presented), 0.3, "the window showed before the delay")
        XCTAssertTrue(try XCTUnwrap(host.window).isVisible)

        let parent = sheetHost()
        defer { parent.close() }
        let sheet = make()
        sheet.present(.delayed(0.3, host: parent))
        XCTAssertTrue(Hosting.eventually { parent.attachedSheet === sheet.window })
    }

    func testClosingAsksTheModel() throws {
        let model = TestModel()
        model.closeAllowed = false
        let host = make(model)
        host.present(.window)
        let window = try XCTUnwrap(host.window)
        window.performClose(nil)
        XCTAssertTrue(window.isVisible, "the window closed although its model said no")
        model.closeAllowed = true
        window.performClose(nil)
        XCTAssertFalse(window.isVisible)
    }

    /// Return and Esc press the model's buttons, and the model finishes the run with what it was given.
    func testTheModalReturnsWhatTheModelFinishesWith() {
        func ask(_ action: @escaping @MainActor (NSWindow, AskModel) -> Void) -> String? {
            let model = AskModel()
            let host = Hosted(model: model, spec: WindowSpec(chrome: .appKit(title: { _ in "Ask" }))) { AskView(model: $0) }
            var outcome: String? = "unset"
            Hosting.whileModal({ action($0, model) }, run: { outcome = host.runModally() })
            return outcome
        }
        XCTAssertEqual(ask { window, _ in Hosting.press(.return, in: window) }, "ok")
        XCTAssertNil(ask { window, _ in Hosting.press(.escape, in: window) })
        XCTAssertEqual(ask { _, model in model.finish("x") }, "x")
    }

    func testTheModalsCloseButtonCancels() {
        let host = Hosted(model: AskModel(), spec: WindowSpec(chrome: .appKit(title: { _ in "Ask" }))) { AskView(model: $0) }
        var outcome: String? = "unset"
        Hosting.whileModal({ $0.performClose(nil) }, run: { outcome = host.runModally() })
        XCTAssertNil(outcome)
    }

    func testAClosedWindowLetsGoOfItsModel() {
        weak var model: TestModel?, host: HostWindow?, window: NSWindow?
        autoreleasepool {
            let shown = Hosted(model: TestModel(), spec: WindowSpec(chrome: .appKit(title: { _ in "Test" }))) { TestView(model: $0) }
            (model, host, window) = (shown.model, shown, shown.window)
            shown.present(.window)
            shown.close()
        }
        weak var modal: AskModel?
        autoreleasepool {
            let asked = Hosted(model: AskModel(), spec: WindowSpec(chrome: .appKit(title: { _ in "Ask" }))) { AskView(model: $0) }
            modal = asked.model
            Hosting.whileModal({ $0.performClose(nil) }, run: { _ = asked.runModally() })
        }
        XCTAssertTrue(Hosting.released { model == nil && host == nil && window == nil && modal == nil })
        XCTAssertNil(model)
        XCTAssertNil(host)
        XCTAssertNil(window)
        XCTAssertNil(modal)
    }

    /// AppKit's chrome: HostWindow sets the title, sets it again when the language changes, and bridges nothing, so a
    /// title the SwiftUI content gives as well never reaches the window.
    func testTheTitleFollowsTheLanguage() throws {
        let english = manager(.en)
        let spec = WindowSpec(chrome: .appKit(title: { $0.t("menu_about", "Test Archiver") }))
        let host = Hosted(model: TestModel(), spec: spec, localization: english) { TitledView(model: $0) }
        opened.append(host)
        host.present(.window)
        let window = try XCTUnwrap(host.window)
        func about(_ language: LocalizationManager.Language) throws -> String {
            try text("menu_about", in: language).replacingOccurrences(of: "%@", with: "Test Archiver")
        }
        Hosting.spin(0.2)
        XCTAssertEqual(window.title, try about(.en))
        english.current = .tr
        Hosting.spin(0.2)
        XCTAssertEqual(window.title, try about(.tr))
        XCTAssertEqual(host.bridging, [])
    }

    /// SwiftUI's chrome: the title is bridged in from the start, and follows the language.
    func testABridgedTitleIsThereFromTheStartAndFollowsTheLanguage() throws {
        let english = manager(.en)
        let host = Hosted(model: TestModel(), spec: WindowSpec(chrome: .bridged(.title)), localization: english) { TitledView(model: $0) }
        opened.append(host)
        host.present(.window)
        let window = try XCTUnwrap(host.window)
        let title = try text("prefs_title", in: .en), turkish = try text("prefs_title", in: .tr)
        XCTAssertTrue(Hosting.eventually { window.title == title }, window.title)
        english.current = .tr
        XCTAssertTrue(Hosting.eventually { window.title == turkish }, window.title)
        XCTAssertEqual(host.bridging, .title)
    }
}
