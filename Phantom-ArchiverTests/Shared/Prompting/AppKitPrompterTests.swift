import AppKit
import XCTest
@testable import PhantomArchiver

/// The questions as the user sees them, each in the question window, run modally and unseen and answered as a user
/// would: a question's button, boxes and box against seeing it again; an error, with its details copied where the test
/// keeps them instead of the pasteboard; the password; what to do with the items already there. The tests elsewhere
/// answer through DebugPrompter, so this is the only place the app's own questions run.
@MainActor
final class AppKitPrompterTests: XCTestCase {
    private var copied: [String] = []

    private var prompter: AppKitPrompter {
        AppKitPrompter { [unowned self] in copied.append($0) }
    }

    /// Runs `body`, which asks, with `action` done to the question window once it is up, its accessibility tree woken.
    private func answering(_ action: @escaping @MainActor (NSWindow) -> Void, run body: () -> Void) {
        Hosting.whileModal({ window in
            XCTAssertTrue(Hosting.wakeAccessibility(of: window), "SwiftUI built no accessibility tree")
            action(window)
        }, run: body)
    }

    private func confirmation() -> Question {
        Question(topic: .confirmation, title: "Delete?", message: "a.txt", buttons: [loc.t("delete"), loc.t("cancel")], destructive: true)
    }

    func testReturnAndEscAnswerAQuestion() {
        var answers: [Answer] = []
        answering({ _ = Hosting.press(.return, in: $0) }, run: { answers.append(prompter.ask(confirmation())) })
        answering({ _ = Hosting.press(.escape, in: $0) }, run: { answers.append(prompter.ask(confirmation())) })
        XCTAssertEqual(answers, [Answer(button: 0), Answer(button: 1)])
    }

    /// A question without a button named Cancel, as the associations question has, takes no Esc.
    func testAQuestionWithoutCancelTakesNoEsc() {
        let question = Question(topic: .associations, title: "Which?", buttons: [loc.t("assoc_make_default"), loc.t("assoc_not_now")])
        var answer: Answer?
        answering({ window in
            XCTAssertFalse(Hosting.press(.escape, in: window))
            XCTAssertTrue(NSApp.modalWindow === window, "the window went")
            XCTAssertTrue(Hosting.press(loc.t("assoc_not_now"), in: window))
        }, run: { answer = prompter.ask(question) })
        XCTAssertEqual(answer, Answer(button: 1))
    }

    func testAQuestionsBoxesAndTheBoxAgainstSeeingItAgain() {
        var question = Question(topic: .question, title: "Which?", buttons: [loc.t("ok")])
        question.suppression = loc.t("dont_show_again")
        question.choices = [
            Question.Choice(title: "First", detail: "on", warns: false, isOn: true),
            Question.Choice(title: "Second", detail: "off", warns: true, isOn: false),
        ]
        var answer: Answer?
        answering({ window in
            XCTAssertTrue(Hosting.press("Second", in: window))
            XCTAssertTrue(Hosting.press(loc.t("dont_show_again"), in: window))
            Hosting.press(.return, in: window)
        }, run: { answer = prompter.ask(question) })
        XCTAssertEqual(answer, Answer(button: 0, suppressed: true, chosen: [0, 1]))
    }

    /// An error's output, without the backspaces rar prints and the space around it, is shown and copied by Copy
    /// Details.
    func testAnErrorsDetailsAreShownAndCopied() {
        answering({ window in
            XCTAssertTrue(self.texts(in: window).contains("ERROR: CRC Failed"), "the details are not shown")
            XCTAssertTrue(Hosting.press(loc.t("error_copy_details"), in: window))
        }, run: { prompter.report(Report(kind: .error, title: "Failed", detail: "a.zip", details: "  ERROR: CRC\u{8} Failed \n")) })
        XCTAssertEqual(copied, ["ERROR: CRC Failed"])
    }

    /// Without more to it than its message, an error has OK alone; without a message it says the error is unknown.
    func testAnErrorWithoutDetailsHasOKAlone() {
        answering({ window in
            XCTAssertNil(Hosting.control(loc.t("error_copy_details"), in: window), "Copy Details for nothing more")
            XCTAssertTrue(Hosting.press(loc.t("ok"), in: window))
        }, run: { prompter.report(Report(kind: .error, title: "Failed", detail: "same", details: "same")) })
        answering({ window in
            XCTAssertTrue(self.texts(in: window).contains(loc.t("unknown_error")), "the error is not said to be unknown")
            Hosting.press(.return, in: window)
        }, run: { prompter.report(Report(kind: .error, title: "Failed", detail: "", details: nil)) })
        XCTAssertEqual(copied, [])
    }

    func testInformationEndsWithOK() {
        var shown = false
        answering({ window in
            XCTAssertTrue(self.texts(in: window).contains("No errors"))
            Hosting.press(.return, in: window)
        }, run: {
            prompter.report(Report(kind: .info, title: "Passed", detail: "No errors"))
            shown = true
        })
        XCTAssertTrue(shown)
    }

    /// The password typed is returned with OK; Cancel returns none. Asked again, the question says the last was wrong.
    func testThePasswordIsReturnedWithOK() {
        var passwords: [String?] = []
        answering({ [unowned self] window in
            XCTAssertTrue(texts(in: window).contains(loc.t("password_required_title")))
            let field = textFields(in: window.contentView).first
            field?.stringValue = "çok gizli"
            field?.delegate?.controlTextDidChange?(Notification(name: NSControl.textDidChangeNotification, object: field))
            Hosting.press(.return, in: window)
        }, run: { passwords.append(prompter.askPassword(archiveName: "a.zip", wrong: false)) })
        answering({ [unowned self] window in
            XCTAssertTrue(texts(in: window).contains(loc.t("password_wrong_title")))
            Hosting.press(.escape, in: window)
        }, run: { passwords.append(prompter.askPassword(archiveName: "a.zip", wrong: true)) })
        XCTAssertEqual(passwords, ["çok gizli", nil])
    }

    func testWhatToDoWithTheItemsAlreadyThere() {
        var modes: [Dialogs.OverwriteMode] = []
        let actions: [@MainActor (NSWindow) -> Void] = [
            { _ = Hosting.press(.return, in: $0) },
            { _ = Hosting.press(loc.t("overwrite_rename"), in: $0) },
            { _ = Hosting.press(loc.t("overwrite_skip"), in: $0) },
            { _ = Hosting.press(.escape, in: $0) },
        ]
        for action in actions {
            answering(action, run: { modes.append(prompter.askOverwrite(existing: ["a.txt"], dest: "/tmp/out")) })
        }
        XCTAssertEqual(modes, [.overwrite, .rename, .skip, .cancel])
    }

    /// Each question comes with its icon, the caution for an error and the lock for a password, the app's for the rest,
    /// and a question that destroys something says so.
    func testEachQuestionComesWithItsIconAndWhetherItDestroys() {
        var shown: [(PromptModel.Icon, Bool)] = []
        let note: @MainActor (NSWindow) -> Void = { window in
            if let model = HostWindow.registered.compactMap({ $0 as? Hosted<PromptModel, PromptView> }).last?.model {
                shown.append((model.icon, model.destructive))
            }
            _ = Hosting.press(.escape, in: window) || Hosting.press(.return, in: window)
        }
        answering(note, run: { _ = prompter.ask(confirmation()) })
        answering(note, run: { prompter.report(Report(kind: .error, title: "Failed", detail: "a.zip")) })
        answering(note, run: { prompter.report(Report(kind: .info, title: "Passed", detail: "a.zip")) })
        answering(note, run: { _ = prompter.askPassword(archiveName: "a.zip", wrong: false) })
        answering(note, run: { _ = prompter.askOverwrite(existing: ["a.txt"], dest: "/tmp") })
        XCTAssertEqual(shown.map(\.0), [.app, .caution, .app, .lock, .app])
        XCTAssertEqual(shown.map(\.1), [true, false, false, false, false])
    }

    // MARK: Helpers

    /// Every text the window's accessibility tree reads.
    private func texts(in window: NSWindow) -> [String] {
        func walk(_ element: AnyObject) -> [String] {
            let own = ((element as? NSObject)?.value(forKey: "accessibilityValue") as? String).map { [$0] } ?? []
            return own + ((element.accessibilityChildren?() ?? nil) ?? []).flatMap { walk($0 as AnyObject) }
        }
        return window.contentView.map(walk) ?? []
    }

    private func textFields(in view: NSView?) -> [NSTextField] {
        guard let view else { return [] }
        return ((view as? NSTextField).map { [$0] } ?? []) + view.subviews.flatMap { textFields(in: $0) }
    }
}
