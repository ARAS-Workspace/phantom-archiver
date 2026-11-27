import AppKit

/// @witness PrompterTests.testATestRunNeverShowsAQuestion
/// @witness PrompterTests.testTheTestsHoldBackUnansweredQuestions
struct UnansweredPrompter: Prompter {
    func ask(_ question: Question) -> Answer {
        print("unanswered \(question.title.read(loc))")
        return Answer(button: question.topic == .update ? 1 : max(question.buttons.count - 1, 0))
    }

    func report(_ report: Report) { print("unanswered \(report.title): \(report.detail)") }

    func askPassword(archiveName: String, wrong: Bool) -> String? {
        print("unanswered password for \(archiveName)")
        return nil
    }

    func askOverwrite(existing: [String], dest: String) -> Dialogs.OverwriteMode {
        print("unanswered overwrite \(existing.sorted())")
        return .cancel
    }

    func choose(_ panel: Panel) -> [URL] {
        print("unanswered \(panel.title)")
        return []
    }

    func open(_ url: URL) { print("unanswered open \(url.absoluteString)") }

    func createArchive(_ form: CompressFormModel, on host: NSWindow?, completion: @escaping (CompressOptions?) -> Void) {
        print("unanswered \(loc.t("compress_title"))")
        completion(nil)
    }
}
