import AppKit
import Quartz

extension ArchiveOutlineController {
    func quickLook() {
        if let panel = QLPreviewPanel.shared(), panel.isVisible { panel.orderOut(nil); return }
        prepareQuickLook { QLPreviewPanel.shared()?.makeKeyAndOrderFront(nil) }
    }

    func prepareQuickLook(completion: @escaping () -> Void) {
        guard let info = model.info else { return }
        let files = model.selection.filter { !$0.isDir }
        guard !files.isEmpty else { return }
        let tmp = TempDirs.make("ql")
        Ops.extract(
            .init(info: info, names: files.map { $0.path }, dest: tmp), password: model.password, accepted: model.passwordAccepted,
            host: view.window, quiet: true
        ) { [weak self] ok, pw in
            guard let self else { return }
            self.model.keep(pw, accepted: ok)
            guard ok else { return }
            self.previewURLs = files.map { URL(fileURLWithPath: ArchiveWindowModel.extracted($0, in: tmp)) }
            completion()
        }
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
