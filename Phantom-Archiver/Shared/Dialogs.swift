import AppKit

/// @witness PrompterTests.testTheAppAsksThroughTheDebugAnswersInFrontOfTheScreen
/// @witness PrompterTests.testATestRunNeverShowsAQuestion
enum Dialogs {
    static var prompter: any Prompter = defaultPrompter

    static var defaultPrompter: any Prompter {
        DebugPrompter(base: UnseenWindows.isOn ? UnansweredPrompter() : AppKitPrompter())
    }

    static func activate() { NSApp.activate(ignoringOtherApps: true) }

    /// @witness ArchiveWindowViewTests.testTheEmptyWindowOffersOpenAndNew
    /// @witness ArchiveWindowTests.testArchivesDroppedAloneOpenInTheirOwnWindows
    /// @witness ArchiveWindowTests.testItemsDroppedOntoAnOpenArchiveOpenOrCreateArchives
    /// @witness ModelViewControllerTests.testAModalRunFromTheMainQueueFollowsTheModel
    static func later(_ action: @escaping @MainActor () -> Void) {
        RunLoop.main.perform(inModes: [.common]) { MainActor.assumeIsolated(action) }
    }

    /// @witness LaunchQuestionsTests.testASheetIsWaitedFor
    /// @witness LaunchQuestionsTests.testAModalWindowIsWaitedFor
    /// @witness LaunchQuestionsTests.testAnOperationIsWaitedFor
    static var isBusy: Bool {
        NSApp.modalWindow != nil || OperationCenter.running > 0 || NSApp.windows.contains { $0.isVisible && $0.attachedSheet != nil }
    }

    private(set) static var waiting = 0

    /// @witness LaunchQuestionsTests.testNothingUpRunsAtOnce
    /// @witness LaunchQuestionsTests.testTheAssociationsQuestionWaitsForAnOpenSheet
    /// @witness LaunchQuestionsTests.testTheUpdateAlertWaitsForAnOpenSheet
    static func whenIdle(_ block: @escaping () -> Void) {
        guard isBusy else { block(); return }
        waiting += 1
        func check() {
            guard !isBusy else {
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.5, execute: check)
                return
            }
            waiting -= 1
            block()
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5, execute: check)
    }

    /// @witness DebugAnswersTests.testAPageIsPrintedInsteadOfOpened
    static func openInBrowser(_ page: URL) {
        prompter.openInBrowser(page)
    }

    static func askPassword(archiveName: String, wrong: Bool = false) -> String? {
        prompter.askPassword(archiveName: archiveName, wrong: wrong)
    }

    enum OverwriteMode { case overwrite, rename, skip, cancel }

    static func askOverwrite(existing: [String], dest: String) -> OverwriteMode {
        prompter.askOverwrite(existing: existing, dest: dest)
    }

    static func error(_ title: String, _ detail: String, details: String? = nil) {
        prompter.report(Report(kind: .error, title: title, detail: detail, details: details))
    }

    static func info(_ title: String, _ detail: String) {
        prompter.report(Report(kind: .info, title: title, detail: detail))
    }

    /// @witness PrompterTests.testTheQuestionsAreAnsweredAndShownInOnePlace
    static func ask(_ question: Question) -> Answer {
        prompter.ask(question)
    }

    /// @witness PrompterTests.testAConfirmationIsAQuestionWithItsButtons
    /// @witness DebugAnswersTests.testAConfirmationIsAnsweredYesUnprinted
    static func confirm(_ title: String, _ detail: String, okTitle: String = loc.t("ok")) -> Bool {
        var question = Question(topic: .confirmation)
        question.title = title
        question.message = detail
        question.buttons.append(okTitle)
        question.buttons.append(loc.t("cancel"))
        return prompter.ask(question).button == 0
    }

    /// @witness PrompterTests.testThePanelsAreValues
    /// @witness DebugAnswersTests.testThePanelsTakeTheDebugAnswers
    /// @witness DebugAnswersTests.testAPanelTakesThePathItIsGiven
    static func choose(_ panel: Panel) -> [URL] {
        prompter.choose(panel)
    }

    static func chooseFolder(title: String, prompt: String, initial: String? = nil) -> String? {
        var panel = Panel()
        panel.title = title
        panel.message = title
        panel.prompt = prompt
        panel.folders = true
        panel.files = false
        panel.createFolders = true
        panel.multiple = false
        if let initial { panel.directory = URL(fileURLWithPath: initial) }
        return prompter.choose(panel).first?.path
    }

    static func chooseFiles(title: String, prompt: String, archivesOnly: Bool) -> [String] {
        var panel = Panel()
        panel.title = title
        panel.message = title
        panel.prompt = prompt
        panel.folders = !archivesOnly
        panel.files = true
        panel.multiple = true
        panel.archivesOnly = archivesOnly
        return prompter.choose(panel).map { $0.path }
    }
}
