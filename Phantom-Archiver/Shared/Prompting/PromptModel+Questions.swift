import Foundation

/// @witness AppKitPrompterTests
/// @witness PreviewCatalogTests.testEveryEntryDrawsInBothLanguagesAndSchemesAndFollowsASwitch
extension PromptModel {
    static func question(_ question: Question) -> PromptModel {
        PromptModel(
            title: question.title, message: question.message, buttons: question.buttons,
            cancelButton: question.buttons.firstIndex { $0.read(loc) == loc.t("cancel") }, suppression: question.suppression,
            choices: question.choices.map { Choice(title: $0.title, detail: $0.detail, warns: $0.warns, isOn: $0.isOn) })
    }

    static func error(title: Phrase, detail: String, details: String?) -> PromptModel {
        let full = (details ?? "").replacingOccurrences(of: "\u{8}", with: "").trimmingCharacters(in: .whitespacesAndNewlines)
        let shown = !full.isEmpty && full != detail ? full : nil
        return PromptModel(icon: .caution, title: title, message: detail.isEmpty ? .key("unknown_error") : .text(detail),
                           buttons: shown == nil ? [.key("ok")] : [.key("ok"), .key("error_copy_details")], details: shown)
    }

    static func info(title: Phrase, detail: Phrase) -> PromptModel {
        PromptModel(title: title, message: detail, buttons: [.key("ok")])
    }

    static func password(archiveName: String, wrong: Bool) -> PromptModel {
        PromptModel(icon: .lock, title: .key(wrong ? "password_wrong_title" : "password_required_title"),
                    message: .key("password_prompt_message", archiveName), buttons: [.key("ok"), .key("cancel")], cancelButton: 1,
                    asksPassword: true)
    }

    static func overwrite(existing: [String], dest: String) -> PromptModel {
        let shown = existing.prefix(5).joined(separator: ", ") + (existing.count > 5 ? " …" : "")
        return PromptModel(title: .key("overwrite_title"), message: .key("overwrite_message", (dest as NSString).lastPathComponent, shown),
                           buttons: ["overwrite_replace", "overwrite_rename", "overwrite_skip", "cancel"].map { .key($0) }, cancelButton: 3)
    }
}
