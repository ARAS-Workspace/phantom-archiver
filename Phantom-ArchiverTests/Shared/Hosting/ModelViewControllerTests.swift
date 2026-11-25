import AppKit
import SwiftUI
import XCTest
@testable import PhantomArchiver

/// A window whose content is drawn by AppKit, in a HostedAppKit, as the windows the archive window opens are: the
/// content follows its model and the language it is drawn in, its controls write to the model, the window fits its
/// content and a modal run returns what the model finishes with. AppKitPreview draws such content in the preview
/// catalog and follows a language switch there. The language managers save to a suite of the class's own.
@MainActor
final class ModelViewControllerTests: XCTestCase {
    private let suiteName = "Phantom-ArchiverTests-ModelViewControllerTests"
    private var defaults: UserDefaults!
    private var manager: LocalizationManager!

    override func setUpWithError() throws {
        defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defaults.removePersistentDomain(forName: suiteName)
        manager = LocalizationManager.preview(.en, defaults: defaults)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suiteName)
        defaults = nil
        manager = nil
    }

    private func host() -> HostedAppKit<SampleModel> {
        HostedAppKit(model: SampleModel(), spec: WindowSpec(chrome: .appKit(title: { _ in "Sample" })), localization: manager) {
            SampleController(model: $0, localization: $1)
        }
    }

    private func sample(_ host: HostedAppKit<SampleModel>) throws -> SampleController {
        try XCTUnwrap(host.controller as? SampleController)
    }

    func testTheContentFollowsTheModelAndTheLanguage() throws {
        let host = host()
        defer { host.close() }
        let content = try sample(host)
        XCTAssertEqual(content.label.stringValue, "OK ")
        host.model.text = "x"
        XCTAssertTrue(Hosting.eventually { content.label.stringValue == "OK x" }, content.label.stringValue)
        host.model.on = true
        XCTAssertTrue(Hosting.eventually { content.box.state == .on })
        manager.current = .tr
        XCTAssertTrue(Hosting.eventually { content.label.stringValue == "Tamam x" }, content.label.stringValue)
        XCTAssertEqual(content.box.title, manager.t("cancel"))
    }

    func testTheControlsWriteToTheModel() throws {
        let host = host()
        defer { host.close() }
        let content = try sample(host)
        Hosting.type("ılık", into: content.field)
        XCTAssertEqual(host.model.text, "ılık")
        content.box.performClick(nil)
        XCTAssertTrue(host.model.on)
        content.box.performClick(nil)
        XCTAssertFalse(host.model.on)
    }

    /// The window fits its content, and follows it as the content grows.
    func testTheWindowFitsItsContent() throws {
        let host = host()
        defer { host.close() }
        let content = try sample(host)
        let window = try XCTUnwrap(host.window)
        XCTAssertEqual(window.contentLayoutRect.size, content.view.fittingSize)
        let width = window.contentLayoutRect.width
        host.model.text = String(repeating: "wide ", count: 40)
        XCTAssertTrue(Hosting.eventually { window.contentLayoutRect.width > width }, "the window kept its width")
        XCTAssertEqual(window.contentLayoutRect.size, content.view.fittingSize)
    }

    /// Return presses the content's button, the close button cancels, and the model finishes the run with what it was
    /// given.
    func testTheModalReturnsWhatTheModelFinishesWith() {
        func run(_ action: @escaping @MainActor (NSWindow, SampleController) -> Void) -> String? {
            let host = host()
            var outcome: String? = "unset"
            Hosting.whileModal({ window in
                guard let content = host.controller as? SampleController else { return XCTFail("no content") }
                action(window, content)
            }, run: { outcome = host.runModally() })
            return outcome
        }
        XCTAssertEqual(run { window, content in
            Hosting.type("done", into: content.field)
            Hosting.press(.return, in: window)
        }, "done")
        XCTAssertNil(run { window, _ in window.performClose(nil) })
    }

    /// Run modally from a block on the main dispatch queue, as an operation's completion runs, the content and the
    /// window's title still follow the model: the queue takes nothing more until that block has returned. They are
    /// read by a timer that fires in the modal run, which turns the loop in its own mode, until both follow or 5 s have
    /// passed: a failure means they never followed in the run, not that they were read too early.
    func testAModalRunFromTheMainQueueFollowsTheModel() {
        let model = SampleModel()
        let host = HostedAppKit(model: model, spec: WindowSpec(chrome: .appKit(title: { _ in "Sample " + model.text })),
                                localization: manager) { SampleController(model: $0, localization: $1) }
        var followed: [Bool] = []
        var returned = false
        DispatchQueue.main.async {
            MainActor.assumeIsolated {
                Hosting.whileModal({ window in
                    guard let content = host.controller as? SampleController else { return XCTFail("no content") }
                    Hosting.type("x", into: content.field)
                    let typed = Date()
                    RunLoop.main.add(Timer(timeInterval: 0.05, repeats: true) { timer in
                        MainActor.assumeIsolated {
                            followed = [content.label.stringValue == "OK x", window.title == "Sample x"]
                            guard followed == [true, true] || Date().timeIntervalSince(typed) > 5 else { return }
                            timer.invalidate()
                            window.performClose(nil)
                        }
                    }, forMode: .common)
                }, run: { _ = host.runModally(); returned = true })
            }
        }
        XCTAssertTrue(Hosting.eventually(within: 10) { returned }, "the modal run did not end")
        XCTAssertEqual(followed, [true, true], "[content, title]")
    }

    func testAPreviewDrawsTheContentAndFollowsASwitch() throws {
        let preview = { AppKitPreview { SampleController(model: SampleModel(), localization: $0) } }
        let english = try Hosting.image(preview().environment(manager))
        let turkish = LocalizationManager.preview(.tr, defaults: defaults)
        let fresh = try Hosting.image(preview().environment(turkish))
        XCTAssertFalse(Hosting.same(english, fresh), "the preview drew one language")
        let host = Hosting.view(preview().environment(manager))
        _ = try Hosting.image(of: host)
        manager.current = .tr
        assertSameImage(try Hosting.image(of: host), fresh, "the preview kept its language")
    }
}

@MainActor
@Observable
private final class SampleModel: ModalModel {
    var text = ""
    var on = false
    @ObservationIgnored var finish: (String?) -> Void = { _ in }
}

@MainActor
private final class SampleController: ModelViewController {
    let model: SampleModel
    let label = NSTextField(labelWithString: "")
    let field = NSTextField(string: "")
    let box = NSButton(checkboxWithTitle: "", target: nil, action: nil)
    let done = NSButton(title: "Done", target: nil, action: nil)

    init(model: SampleModel, localization: LocalizationManager) {
        self.model = model
        super.init(localization: localization)
    }

    required init?(coder: NSCoder) { fatalError("made in code") }

    override func build() -> NSView {
        controls.edits(field) { [unowned self] in model.text = $0 }
        controls.on(box) { [unowned self] in model.on = box.state == .on }
        controls.on(done) { [unowned self] in model.finish(model.text) }
        done.keyEquivalent = "\r"
        field.widthAnchor.constraint(equalToConstant: 200).isActive = true
        let stack = NSStackView(views: [label, field, box, done])
        stack.orientation = .vertical
        stack.edgeInsets = NSEdgeInsets(top: 20, left: 20, bottom: 20, right: 20)
        return stack
    }

    override func render() {
        label.stringValue = localization.t("ok") + " " + model.text
        box.title = localization.t("cancel")
        box.state = model.on ? .on : .off
    }
}
