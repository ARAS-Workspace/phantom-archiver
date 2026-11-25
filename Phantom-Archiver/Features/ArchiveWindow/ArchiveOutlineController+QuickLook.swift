import AppKit
import Quartz

extension ArchiveOutlineController {
    func quickLook() {
        if let panel = QLPreviewPanel.shared(), panel.isVisible { panel.orderOut(nil); return }
        guard model.selection.contains(where: { !$0.isDir }) else { return }
        prepareQuickLook { QLPreviewPanel.shared()?.makeKeyAndOrderFront(nil) }
    }

    /// @witness ArchiveWindowViewTests.testQuickLookShowsTheLatestSelectionFromOneCopy
    /// @witness ArchiveWindowViewTests.testQuickLookTakesTheFilesSelectedAndKeepsThePassword
    func prepareQuickLook(completion: @escaping () -> Void) {
        guard let info = model.info else { return }
        previewGeneration += 1
        let generation = previewGeneration
        let files = model.selection.filter { !$0.isDir }
        guard !files.isEmpty else {
            show([], from: nil)
            return completion()
        }
        let tmp = TempDirs.make(.quickLook)
        Ops.extract(
            .init(info: info, names: files.map { $0.path }, dest: tmp), password: model.password, accepted: model.passwordAccepted,
            host: view.window, quiet: true
        ) { [weak self] ok, pw in
            self?.model.keep(pw, accepted: ok)
            guard let self, ok, generation == self.previewGeneration else {
                try? FileManager.default.removeItem(atPath: tmp)
                return
            }
            self.show(files.map { URL(fileURLWithPath: ArchiveWindowModel.extracted($0, in: tmp)) }, from: tmp)
            completion()
        }
    }

    /// @witness ArchiveWindowViewTests.testQuickLookShowsTheLatestSelectionFromOneCopy
    func clearPreview() {
        previewGeneration += 1
        show([], from: nil)
    }

    private func show(_ urls: [URL], from folder: String?) {
        if let previewFolder { try? FileManager.default.removeItem(atPath: previewFolder) }
        previewFolder = folder
        previewURLs = urls
    }
}

/// @witness ArchiveWindowViewTests.testQuickLookFindsTheListsControllerInTheResponderChain
extension ArchiveOutlineController: QLPreviewPanelDataSource, QLPreviewPanelDelegate {
    func numberOfPreviewItems(in panel: QLPreviewPanel!) -> Int { previewURLs.count }
    func previewPanel(_ panel: QLPreviewPanel!, previewItemAt index: Int) -> QLPreviewItem! { previewURLs[index] as NSURL }
    func previewPanel(_ panel: QLPreviewPanel!, handle event: NSEvent!) -> Bool {
        if event.type == .keyDown, let ch = event.charactersIgnoringModifiers?.unicodeScalars.first,
           ch == UnicodeScalar(NSUpArrowFunctionKey) || ch == UnicodeScalar(NSDownArrowFunctionKey) {
            outline.keyDown(with: event)
            return true
        }
        return false
    }
}
