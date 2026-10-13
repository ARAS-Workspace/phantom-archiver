#if DEBUG
import Foundation

/// The questions the previews show, their texts read in the language each preview is drawn in.
@MainActor
enum PreviewPrompts {
    static func delete() -> PromptModel {
        PromptModel(title: .key("delete_confirm_title", 3),
                    message: Phrase { "Fotoğraflar 2025.zip" + $0.t("delete_confirm_irreversible") },
                    buttons: [.key("delete"), .key("cancel")], cancelButton: 1, destructive: true)
    }

    static func associations() -> PromptModel {
        let current = Phrase.key("assoc_current", "Archive Utility")
        let images = Phrase { $0.t("assoc_current", "DiskImageMounter") + "  •  " + $0.t("assoc_disk_images_warning") }
        return PromptModel(
            title: .key("assoc_title", "Phantom-Archiver"), message: Phrase { $0.t("assoc_message") + "\n\n" + $0.t("assoc_confirm_note") },
            buttons: [.key("assoc_make_default"), .key("assoc_not_now")],
            choices: [
                .init(title: .text("RAR: RAR, part1.rar, R00"), detail: current, warns: false, isOn: true),
                .init(title: .text("ZIP, 7z"), detail: current, warns: false, isOn: true),
                .init(title: .key("assoc_group_disk_images"), detail: images, warns: true, isOn: false),
            ])
    }

    static func notAgain() -> PromptModel {
        PromptModel(title: .key("quick_actions_need_applications_title", "Phantom-Archiver"),
                    message: .key("quick_actions_need_applications_message", "Phantom-Archiver", "Phantom-Archiver"),
                    buttons: [.key("ok")], suppression: .key("dont_show_again"))
    }

    static func update() -> PromptModel {
        PromptModel(title: .key("update_available_title", "1.1.0"), message: .key("update_available_message", "1.0.0"),
                    buttons: [.key("update_open_download_page"), .key("later"), .key("update_skip_version")])
    }

    static func error() -> PromptModel {
        PromptModel(icon: .caution, title: .key("extract_failed_title"), message: .text("Yedek.7z: CRC Failed"),
                    buttons: [.key("ok"), .key("error_copy_details")],
                    details: "ERROR: Data Error : belgeler/rapor.pdf\nERROR: CRC Failed : belgeler/tablo.numbers\n\n"
                        + "Archives with Errors: 1")
    }

    static func information() -> PromptModel {
        PromptModel(title: .key("test_passed_title"), message: .key("test_passed_message", "Yedek.7z"), buttons: [.key("ok")])
    }

    static func password() -> PromptModel {
        PromptModel(icon: .lock, title: .key("password_required_title"), message: .key("password_prompt_message", "Yedek.7z"),
                    buttons: [.key("ok"), .key("cancel")], cancelButton: 1, asksPassword: true)
    }

    static func overwrite() -> PromptModel {
        PromptModel(title: .key("overwrite_title"), message: .key("overwrite_message", "Masaüstü", "rapor.pdf, tablo.numbers"),
                    buttons: [.key("overwrite_replace"), .key("overwrite_rename"), .key("overwrite_skip"), .key("cancel")],
                    cancelButton: 3)
    }
}
#endif
