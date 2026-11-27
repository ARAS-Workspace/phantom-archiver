import AppKit
import UniformTypeIdentifiers

/// @witness AppKitPrompterTests
struct AppKitPrompter: Prompter {
    var copy: (String) -> Void = { text in
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }

    func createArchive(_ form: CompressFormModel, on host: NSWindow?, completion: @escaping (CompressOptions?) -> Void) {
        MainActor.assumeIsolated { CompressWindow.present(form, on: host, completion: completion) }
    }

    func ask(_ question: Question) -> Answer {
        let (cancel, reply) = MainActor.assumeIsolated {
            let model = PromptModel.question(question)
            return (model.cancelButton, PromptWindow.run(model))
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

    private func error(_ title: String, _ detail: String, details: String?) {
        let (shown, reply) = MainActor.assumeIsolated {
            let model = PromptModel.error(title: .text(title), detail: detail, details: details)
            return (model.details, PromptWindow.run(model))
        }
        if let shown, reply?.button == 1 { copy(shown) }
    }

    private func info(_ title: String, _ detail: String) {
        _ = MainActor.assumeIsolated {
            PromptWindow.run(PromptModel.info(title: .text(title), detail: .text(detail)))
        }
    }

    func askPassword(archiveName: String, wrong: Bool) -> String? {
        let reply = MainActor.assumeIsolated {
            PromptWindow.run(PromptModel.password(archiveName: archiveName, wrong: wrong))
        }
        guard let reply, reply.button == 0 else { return nil }
        return reply.password
    }

    func askOverwrite(existing: [String], dest: String) -> Dialogs.OverwriteMode {
        let reply = MainActor.assumeIsolated { PromptWindow.run(PromptModel.overwrite(existing: existing, dest: dest)) }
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

    func open(_ url: URL) {
        NSWorkspace.shared.open(url)
    }
}
