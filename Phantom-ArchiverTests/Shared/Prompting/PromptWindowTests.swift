import AppKit
import XCTest
@testable import PhantomArchiver

/// The question window, run modally and unseen: Return presses the first button and Esc the one named Cancel, nothing
/// without one; its boxes, the box against seeing it again and the password reach the reply; it has no close button;
/// and it reads its texts in the language it is drawn in. Its AppKit controls are pressed through accessibility, as
/// VoiceOver presses them.
@MainActor
final class PromptWindowTests: XCTestCase {
    /// What the window returned, once `action` has been done to it, if its run ended by itself.
    private func run(_ model: PromptModel, _ action: @escaping @MainActor (NSWindow) -> Void) -> PromptModel.Reply?? {
        var returned: PromptModel.Reply??
        Hosting.whileModal(action, run: { returned = .some(PromptWindow.run(model)) })
        return returned
    }

    /// A confirmation with two buttons, as dragging an item out asks one.
    private func confirmation() -> PromptModel {
        PromptModel(title: .key("drag_extract_confirm_single", "rapor.pdf", "Masaüstü"), message: .text("Yedek.7z"),
                    buttons: [.key("extract"), .key("cancel")], cancelButton: 1)
    }

    func testAReplyNamesTheButtonTheBoxesAndThePassword() {
        let model = PreviewPrompts.associations()
        XCTAssertEqual(model.chosen, [true, true, false])
        var replies: [PromptModel.Reply?] = []
        model.finish = { replies.append($0) }
        model.chosen[1] = false
        model.suppressed = true
        model.password = "secret"
        model.press(1)
        XCTAssertEqual(replies, [PromptModel.Reply(button: 1, suppressed: false, chosen: [0], password: "secret")],
                       "suppressed without a box against seeing it again")
        let notAgain = PreviewPrompts.notAgain()
        notAgain.finish = { replies.append($0) }
        notAgain.suppressed = true
        notAgain.press(0)
        XCTAssertEqual(replies.last, PromptModel.Reply(button: 0, suppressed: true))
    }

    func testReturnPressesTheFirstButton() {
        XCTAssertEqual(run(confirmation()) { _ = Hosting.press(.return, in: $0) }, .some(PromptModel.Reply(button: 0)))
    }

    func testEscPressesCancel() {
        XCTAssertEqual(run(PreviewPrompts.overwrite()) { _ = Hosting.press(.escape, in: $0) }, .some(PromptModel.Reply(button: 3)))
    }

    /// Without a button named Cancel, as an alert has none, Esc presses nothing.
    func testWithoutCancelEscPressesNothing() {
        let returned = run(PreviewPrompts.associations()) { window in
            XCTAssertFalse(Hosting.press(.escape, in: window))
            XCTAssertTrue(NSApp.modalWindow === window, "the window went")
            Hosting.press(.return, in: window)
        }
        XCTAssertEqual(returned??.button, 0)
    }

    func testTheBoxesReachTheReply() {
        let returned = run(PreviewPrompts.associations()) { window in
            XCTAssertTrue(Hosting.texts(in: window).contains(loc.t("assoc_current", "Archive Utility")), "a box's note is not shown")
            XCTAssertTrue(Hosting.press("ZIP, 7z", in: window))
            XCTAssertTrue(Hosting.press(loc.t("assoc_group_disk_images"), in: window))
            Hosting.press(.return, in: window)
        }
        XCTAssertEqual(returned??.chosen, [0, 2])
    }

    func testTheBoxAgainstSeeingItAgainReachesTheReply() {
        let returned = run(PreviewPrompts.notAgain()) { window in
            XCTAssertTrue(Hosting.press(loc.t("dont_show_again"), in: window))
            Hosting.press(.return, in: window)
        }
        XCTAssertEqual(returned??.suppressed, true)
    }

    /// The password typed reaches the reply, shown or hidden: showing it puts it in a plain field, which keeps it.
    func testThePasswordReachesTheReplyShownOrHidden() {
        let returned = run(PreviewPrompts.password()) { [unowned self] window in
            XCTAssertEqual(fields(in: window.contentView).count, 1, "the password is shown in two fields")
            let secure = try? XCTUnwrap(fields(in: window.contentView).first as? NSSecureTextField)
            let editing = (window.firstResponder as? NSTextView)?.delegate as? NSTextField
            XCTAssertTrue(editing != nil && editing === secure, "the password field is not ready to type in")
            secure?.stringValue = "gizli şifre"
            secure?.delegate?.controlTextDidChange?(Notification(name: NSControl.textDidChangeNotification, object: secure))
            XCTAssertTrue(Hosting.press(loc.t("password_show"), in: window))
            Hosting.spin(0.1)
            let plain = fields(in: window.contentView).first
            XCTAssertFalse(plain is NSSecureTextField, "the password is still hidden")
            XCTAssertEqual(plain?.stringValue, "gizli şifre")
            let typing = (window.firstResponder as? NSTextView)?.delegate as? NSTextField
            XCTAssertTrue(typing != nil && typing === plain, "the shown password is not ready to type in")
            Hosting.press(.return, in: window)
        }
        XCTAssertEqual(returned??.password, "gizli şifre")
    }

    func testTheErrorsSecondButtonIsPressed() {
        let returned = run(PreviewPrompts.error()) { window in
            func texts(_ element: AnyObject) -> [String] {
                let own = ((element as? NSObject)?.value(forKey: "accessibilityValue") as? String).map { [$0] } ?? []
                return own + ((element.accessibilityChildren?() ?? nil) ?? []).flatMap { texts($0 as AnyObject) }
            }
            let shown = window.contentView.map { texts($0) } ?? []
            XCTAssertTrue(shown.contains { $0.contains("CRC Failed : belgeler/tablo.numbers") }, "the details are not shown")
            XCTAssertTrue(Hosting.press(loc.t("error_copy_details"), in: window))
        }
        XCTAssertEqual(returned??.button, 1)
    }

    /// Two buttons stand side by side, the first on the right; from three they stand one above another, the first on
    /// top. The accessibility tree gives the buttons in the order they are laid out.
    func testTheButtonsOrder() {
        func buttons(_ model: PromptModel) -> [String] {
            var order: [String] = []
            _ = run(model) { window in
                func walk(_ element: AnyObject) {
                    if (element.accessibilityRole?() ?? nil) == .button, let label = element.accessibilityLabel?() ?? nil {
                        order.append(label)
                    }
                    for child in (element.accessibilityChildren?() ?? nil) ?? [] { walk(child as AnyObject) }
                }
                if let content = window.contentView { walk(content) }
                Hosting.press(.return, in: window)
            }
            return order
        }
        XCTAssertEqual(buttons(confirmation()), [loc.t("cancel"), loc.t("extract")])
        XCTAssertEqual(buttons(PreviewPrompts.overwrite()),
                       [loc.t("overwrite_replace"), loc.t("overwrite_rename"), loc.t("overwrite_skip"), loc.t("cancel")])
    }

    /// A question without a message shows only its title above its buttons: no empty line.
    func testAQuestionWithoutAMessageShowsNone() {
        let model = PromptModel(title: .text("Done"), message: .text(""), buttons: [.key("ok")])
        let returned = run(model) { window in
            XCTAssertEqual(Hosting.texts(in: window), ["Done"])
            Hosting.press(.return, in: window)
        }
        XCTAssertEqual(returned??.button, 0)
    }

    /// The caution and the app's icon fill their room: the caution, drawn at the size it comes in, stood small.
    func testTheIconsFillTheirRoom() throws {
        for model in [PreviewPrompts.error(), PreviewPrompts.information()] {
            let content = PromptController(model: model, localization: loc).view
            content.layoutSubtreeIfNeeded()
            let icon = try XCTUnwrap(content.subviews.flatMap { [$0] + $0.subviews }.compactMap { $0 as? NSImageView }.first)
            let rep = try XCTUnwrap(icon.bitmapImageRepForCachingDisplay(in: icon.bounds))
            icon.cacheDisplay(in: icon.bounds, to: rep)
            let scale = CGFloat(rep.pixelsHigh) / icon.bounds.height
            let inked = (0..<rep.pixelsHigh).filter { row in
                (0..<rep.pixelsWide).contains { (rep.colorAt(x: $0, y: row)?.alphaComponent ?? 0) > 0.1 }
            }
            let height = CGFloat((inked.last ?? 0) - (inked.first ?? 0)) / scale
            XCTAssertGreaterThan(height, 48, "\(model.icon): the icon stands \(height) points tall in its 64")
        }
    }

    func testTheWindowHasNoTitleNorCloseButton() throws {
        let window = PromptWindow.make(PreviewPrompts.information())
        defer { window.close() }
        let shown = try XCTUnwrap(window.window)
        XCTAssertEqual(shown.title, "")
        XCTAssertFalse(shown.styleMask.contains(.closable))
    }

    /// The window draws in the language of the manager it is given, whatever the app's.
    func testTheWindowDrawsInTheLanguageItIsGiven() throws {
        let language = loc.current
        let saved = UserDefaults.standard.object(forKey: LocalizationManager.defaultsKey)
        defer {
            loc.current = language
            UserDefaults.standard.set(saved, forKey: LocalizationManager.defaultsKey)
        }
        let turkish = LocalizationManager.preview(.tr)
        var drawn: [NSBitmapImageRep] = []
        for app in [LocalizationManager.Language.en, .tr] {
            loc.current = app
            drawn.append(try Hosting.image(of: PromptController(model: PreviewPrompts.password(), localization: turkish).view))
        }
        assertSameImage(drawn[0], drawn[1], "the window read the app's language")
    }

    /// The window's text fields shown that take typing, top to bottom.
    private func fields(in view: NSView?) -> [NSTextField] {
        guard let view, !view.isHidden else { return [] }
        let own = (view as? NSTextField).flatMap { $0.isEditable ? [$0] : nil } ?? []
        return own + view.subviews.flatMap { fields(in: $0) }
    }
}
