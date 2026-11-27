import AppKit
import UniformTypeIdentifiers

extension ArchiveOutlineController {
    func outlineView(
        _ outlineView: NSOutlineView, validateDrop info: NSDraggingInfo, proposedItem item: Any?, proposedChildIndex index: Int
    ) -> NSDragOperation {
        guard info.draggingSource as? NSOutlineView !== outlineView else { return [] }
        guard let urls = info.draggingPasteboard.readObjects(forClasses: [NSURL.self]) as? [URL], !urls.isEmpty else { return [] }
        outlineView.setDropItem(nil, dropChildIndex: NSOutlineViewDropOnItemIndex)
        return .copy
    }
    func outlineView(_ outlineView: NSOutlineView, acceptDrop info: NSDraggingInfo, item: Any?, childIndex index: Int) -> Bool {
        guard let urls = info.draggingPasteboard.readObjects(forClasses: [NSURL.self]) as? [URL], !urls.isEmpty else { return false }
        archive?.handleDrop(urls)
        return true
    }

    func outlineView(
        _ outlineView: NSOutlineView, draggingSession session: NSDraggingSession, willBeginAt screenPoint: NSPoint,
        forItems draggedItems: [Any]
    ) {
        forming?.begin(draggedItems.compactMap { $0 as? Node })
        forming = nil
    }

    func outlineView(_ outlineView: NSOutlineView, pasteboardWriterForItem item: Any) -> NSPasteboardWriting? {
        guard let node = item as? Node, !Self.promisedName(node).isEmpty else { return nil }
        let type: String
        if node.isDir {
            type = UTType.folder.identifier
        } else {
            type = UTType(filenameExtension: (node.name as NSString).pathExtension)?.identifier ?? UTType.data.identifier
        }
        let drag = forming ?? DragOut()
        forming = drag
        let provider = NSFilePromiseProvider(fileType: type, delegate: self)
        provider.userInfo = DragOut.Item(node: node, drag: drag)
        return provider
    }
}

/// @witness ArchiveWindowDragTests
/// @witness ArchiveWindowDragTests.testItemsDraggedOutOfADownloadedArchiveCarryItsQuarantine
/// @witness ArchiveWindowDragTests.testAnEncryptedArchiveAsksItsPasswordOnce
/// @witness ArchiveWindowDragTests.testANameThatClimbsOutBringsTheArchivesItem
extension ArchiveOutlineController: NSFilePromiseProviderDelegate {
    /// @witness ArchiveWindowDragTests.testAFolderThatClimbsIsGivenTheNameItIsWrittenAs
    static func promisedName(_ node: Node) -> String {
        (ArchiveWindowModel.extracted(node, in: "") as NSString).lastPathComponent
    }

    func filePromiseProvider(_ filePromiseProvider: NSFilePromiseProvider, fileNameForType fileType: String) -> String {
        (filePromiseProvider.userInfo as? DragOut.Item).map { Self.promisedName($0.node) } ?? "file"
    }
    func operationQueue(for filePromiseProvider: NSFilePromiseProvider) -> OperationQueue { promiseQueue }

    func filePromiseProvider(
        _ filePromiseProvider: NSFilePromiseProvider, writePromiseTo url: URL, completionHandler: @escaping (Error?) -> Void
    ) {
        guard let item = filePromiseProvider.userInfo as? DragOut.Item else { completionHandler(nil); return }
        let sem = DispatchSemaphore(value: 0)
        var error: Error?
        MainLoop.later { [self] in
            item.drag.write(item.node, to: url, model: model, host: view.window) { failure in
                error = failure
                sem.signal()
            }
        }
        sem.wait()
        MainLoop.later { item.drag.kept() }
        completionHandler(error)
    }
}
