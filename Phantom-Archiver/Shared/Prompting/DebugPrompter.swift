import AppKit

/// @witness DebugAnswersTests
/// @witness PrompterTests.testTheTestsHoldBackUnansweredQuestions
struct DebugPrompter: Prompter {
    let base: any Prompter
    var environment: () -> [String: String] = { ProcessInfo.processInfo.environment }

    func ask(_ question: Question) -> Answer {
        let variables = environment()
        guard DebugVariable.confirm.value(in: variables) != nil else { return base.ask(question) }
        switch question.topic {
        case .confirmation:
            return Answer(button: DebugVariable.confirm.value(in: variables) == "no" ? 1 : 0)
        case .question:
            print("\(question.title.read(loc)): \(question.message.read(loc))")
            return Answer(button: 0)
        case .associations:
            print("\(question.title.read(loc)): \(question.message.read(loc))")
            return Answer(button: 1)
        case .update:
            print("\(question.title.read(loc)): \(question.message.read(loc))")
            switch DebugVariable.update.value(in: variables) {
            case "download": return Answer(button: 0)
            case "skip": return Answer(button: 2)
            default: return Answer(button: 1)
            }
        case .rarToolMissing:
            print("\(question.title.read(loc)): \(question.message.read(loc))")
            switch DebugVariable.rarTool.value(in: variables) {
            case "choose": return Answer(button: 0)
            case "download": return Answer(button: 1)
            default: return Answer(button: 2)
            }
        case .rarToolDownloading:
            print("\(question.title.read(loc)): \(question.message.read(loc))")
            return Answer(button: 0)
        }
    }

    func report(_ report: Report) {
        guard DebugVariable.confirm.value(in: environment()) != nil else { return base.report(report) }
        print("\(report.title): \(report.detail)")
    }

    func askPassword(archiveName: String, wrong: Bool) -> String? {
        if let answer = (wrong ? DebugVariable.passwordRetry : DebugVariable.password).value(in: environment()) {
            return answer == "__cancel__" ? nil : answer
        }
        return base.askPassword(archiveName: archiveName, wrong: wrong)
    }

    func askOverwrite(existing: [String], dest: String) -> Dialogs.OverwriteMode {
        switch DebugVariable.overwrite.value(in: environment()) {
        case "overwrite": return .overwrite
        case "rename": return .rename
        case "skip": return .skip
        case "cancel": return .cancel
        default: return base.askOverwrite(existing: existing, dest: dest)
        }
    }

    func choose(_ panel: Panel) -> [URL] {
        let variables = environment()
        guard DebugVariable.confirm.value(in: variables) != nil else { return base.choose(panel) }
        print("choose \(panel.title)")
        return DebugVariable.choose.value(in: variables).map { [URL(fileURLWithPath: $0)] } ?? []
    }

    func open(_ url: URL) {
        guard DebugVariable.confirm.value(in: environment()) != nil else { return base.open(url) }
        print("open \(url.absoluteString)")
    }

    /// @witness DebugAnswersTests.testCreateArchiveIsPrintedAndCancelled
    func createArchive(_ form: CompressFormModel, on host: NSWindow?, completion: @escaping (CompressOptions?) -> Void) {
        let variables = environment()
        if DebugVariable.compress.value(in: variables) == "window" {
            return AppKitPrompter().createArchive(form, on: host, completion: completion)
        }
        guard DebugVariable.confirm.value(in: variables) != nil else { return base.createArchive(form, on: host, completion: completion) }
        print("\(loc.t("compress_title")): \(MainActor.assumeIsolated { form.path })")
        completion(nil)
    }
}
