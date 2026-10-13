import AppKit
import UniformTypeIdentifiers

/// The questions as the user sees them: each in the app's question window, run modally over the app brought to the
/// front, and the system's panels and browser.
struct AppKitPrompter: Prompter {
    /// Where Copy Details puts an error's output: the general pasteboard; tests keep it.
    var copy: (String) -> Void = { text in
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }

    func ask(_ question: Question) -> Answer {
        let cancel = question.buttons.firstIndex(of: loc.t("cancel"))
        let reply = MainActor.assumeIsolated {
            PromptWindow.run(PromptModel(
                title: .text(question.title), message: .text(question.message), buttons: question.buttons.map(Phrase.text),
                cancelButton: cancel, destructive: question.destructive, suppression: question.suppression.map(Phrase.text),
                choices: question.choices.map {
                    PromptModel.Choice(title: .text($0.title), detail: .text($0.detail), warns: $0.warns, isOn: $0.isOn)
                }))
        }
        guard let reply else { return Answer(button: cancel ?? question.buttons.count - 1) }
        return Answer(button: reply.button, suppressed: reply.suppressed, chosen: reply.chosen)
    }

    func report(_ report: Report) {
        switch report.kind {
        case .error: error(report.title, report.detail, details: report.details)
        case .info: info(report.title, report.detail)
        }
    }

    /// An error, with its whole output beneath and Copy Details when there is more to it than the message.
    private func error(_ title: String, _ detail: String, details: String?) {
        let message = detail.isEmpty ? loc.t("unknown_error") : detail
        let full = (details ?? "").replacingOccurrences(of: "\u{8}", with: "").trimmingCharacters(in: .whitespacesAndNewlines)
        let shown = !full.isEmpty && full != detail ? full : nil
        let buttons: [Phrase] = shown == nil ? [.text(loc.t("ok"))] : [.text(loc.t("ok")), .text(loc.t("error_copy_details"))]
        let reply = MainActor.assumeIsolated {
            PromptWindow.run(PromptModel(icon: .caution, title: .text(title), message: .text(message), buttons: buttons, details: shown))
        }
        if let shown, reply?.button == 1 { copy(shown) }
    }

    private func info(_ title: String, _ detail: String) {
        _ = MainActor.assumeIsolated {
            PromptWindow.run(PromptModel(title: .text(title), message: .text(detail), buttons: [.text(loc.t("ok"))]))
        }
    }

    func askPassword(archiveName: String, wrong: Bool) -> String? {
        let reply = MainActor.assumeIsolated {
            PromptWindow.run(PromptModel(
                icon: .lock, title: .text(wrong ? loc.t("password_wrong_title") : loc.t("password_required_title")),
                message: .text(loc.t("password_prompt_message", archiveName)),
                buttons: [.text(loc.t("ok")), .text(loc.t("cancel"))], cancelButton: 1, asksPassword: true))
        }
        guard let reply, reply.button == 0 else { return nil }
        return reply.password
    }

    func askOverwrite(existing: [String], dest: String) -> Dialogs.OverwriteMode {
        let shown = existing.prefix(5).joined(separator: ", ") + (existing.count > 5 ? " …" : "")
        let buttons = ["overwrite_replace", "overwrite_rename", "overwrite_skip", "cancel"].map { Phrase.text(loc.t($0)) }
        let reply = MainActor.assumeIsolated {
            PromptWindow.run(PromptModel(
                title: .text(loc.t("overwrite_title")),
                message: .text(loc.t("overwrite_message", (dest as NSString).lastPathComponent, shown)), buttons: buttons, cancelButton: 3))
        }
        switch reply?.button {
        case 0: return .overwrite
        case 1: return .rename
        case 2: return .skip
        default: return .cancel
        }
    }

    func choose(_ request: Panel) -> [URL] {
        Dialogs.activate()
        let panel = request.kind == .open ? openPanel(request) : NSSavePanel()
        panel.title = request.title
        if let message = request.message { panel.message = message }
        if let prompt = request.prompt { panel.prompt = prompt }
        if let name = request.name { panel.nameFieldStringValue = name }
        if request.createFolders { panel.canCreateDirectories = true }
        if let directory = request.directory { panel.directoryURL = directory }
        guard panel.runModal() == .OK else { return [] }
        return (panel as? NSOpenPanel)?.urls ?? panel.url.map { [$0] } ?? []
    }

    /// An open panel with what it may choose: files, folders, more than one, and the archives the app opens.
    private func openPanel(_ request: Panel) -> NSOpenPanel {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = request.folders
        panel.canChooseFiles = request.files
        panel.allowsMultipleSelection = request.multiple
        if request.archivesOnly {
            var types: [UTType] = [.archive]
            if let utType = UTType("com.rarlab.rar-archive") { types.append(utType) }
            if let utType = UTType("com.arasworkspace.Phantom-Archiver.archive") { types.append(utType) }
            for ext in Formats.openable { if let utType = UTType(filenameExtension: ext) { types.append(utType) } }
            panel.allowedContentTypes = types
            panel.allowsOtherFileTypes = true
        }
        return panel
    }

    func openInBrowser(_ page: URL) {
        NSWorkspace.shared.open(page)
    }
}
