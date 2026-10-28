import AppKit
import UniformTypeIdentifiers

extension NSPasteboard.PasteboardType {
    /// An archive window's item being dragged, which its own list takes as a move.
    static let archiveItem = NSPasteboard.PasteboardType("com.arasworkspace.Phantom-Archiver.archive-item")
}

/// A file promise that also carries the item's path in its archive, under the app's own type.
final class ArchiveItemPromise: NSFilePromiseProvider {
    override func writableTypes(for pasteboard: NSPasteboard) -> [NSPasteboard.PasteboardType] {
        super.writableTypes(for: pasteboard) + [.archiveItem]
    }

    override func pasteboardPropertyList(forType type: NSPasteboard.PasteboardType) -> Any? {
        guard type == .archiveItem else { return super.pasteboardPropertyList(forType: type) }
        return (userInfo as? Node)?.path
    }
}

/// Drops onto the list, drags inside it, which move items, and drags out of it to Finder as file promises extracted
/// when Finder asks.
extension ArchiveOutlineController {
    /// A drop from Finder opens archives and adds other files; the list's own items dragged inside it move, into the
    /// folder under the drop: a folder's row, a file's folder, or the top.
    func outlineView(
        _ outlineView: NSOutlineView, validateDrop info: NSDraggingInfo, proposedItem item: Any?, proposedChildIndex index: Int
    ) -> NSDragOperation {
        if info.draggingSource as? NSOutlineView === outlineView {
            guard info.draggingPasteboard.types?.contains(.archiveItem) == true else { return [] }
            let target = Self.folder(under: item as? Node)
            let folder = target?.path ?? ""
            guard Self.moves(ArchiveWindowModel.paths(for: dragNodes), into: folder) else { return [] }
            outlineView.setDropItem(target, dropChildIndex: NSOutlineViewDropOnItemIndex)
            dropFolder = folder
            return .move
        }
        // Another archive window's items carry no file to add, only promises
        guard let urls = info.draggingPasteboard.readObjects(forClasses: [NSURL.self]) as? [URL], !urls.isEmpty else { return [] }
        outlineView.setDropItem(nil, dropChildIndex: NSOutlineViewDropOnItemIndex)
        return .copy
    }

    func outlineView(_ outlineView: NSOutlineView, acceptDrop info: NSDraggingInfo, item: Any?, childIndex index: Int) -> Bool {
        if info.draggingSource as? NSOutlineView === outlineView {
            archive?.moveItems(ArchiveWindowModel.paths(for: dragNodes), into: Self.folder(under: item as? Node)?.path ?? "")
            return true
        }
        guard let urls = info.draggingPasteboard.readObjects(forClasses: [NSURL.self]) as? [URL], !urls.isEmpty else { return false }
        archive?.handleDrop(urls)
        return true
    }

    /// The folder a drop onto `node` goes into: the node when it is a folder, a file's folder, nil for the top.
    static func folder(under node: Node?) -> Node? {
        guard let node else { return nil }
        let folder = node.isDir ? node : node.parent
        return folder?.path.isEmpty == false ? folder : nil
    }

    /// Whether moving `paths` into `folder` changes anything: an item not there yet, and no folder into itself.
    static func moves(_ paths: [String], into folder: String) -> Bool {
        !Ops.movePairs(paths, into: folder).isEmpty && !paths.contains { folder == $0 || folder.hasPrefix($0 + "/") }
    }

    // Dragging from the archive to Finder (file promises)
    func outlineView(
        _ outlineView: NSOutlineView, draggingSession session: NSDraggingSession, willBeginAt screenPoint: NSPoint,
        forItems draggedItems: [Any]
    ) {
        dragNodes = draggedItems.compactMap { $0 as? Node }
        dragDecision = nil
        dragTempDir = nil
        dragExtracted = false
        dragExtractOK = false
        dragPending = dragNodes.count
    }

    func outlineView(_ outlineView: NSOutlineView, pasteboardWriterForItem item: Any) -> NSPasteboardWriting? {
        guard let node = item as? Node else { return nil }
        let type: String
        if node.isDir {
            type = UTType.folder.identifier
        } else {
            type = UTType(filenameExtension: (node.name as NSString).pathExtension)?.identifier ?? UTType.data.identifier
        }
        let provider = ArchiveItemPromise(fileType: type, delegate: self)
        provider.userInfo = node
        return provider
    }
}

extension ArchiveOutlineController: NSFilePromiseProviderDelegate {
    /// Whether `folder` holds `item`, at any depth.
    static func holds(_ folder: Node, _ item: Node) -> Bool { folder.isDir && item.path.hasPrefix(folder.path + "/") }

    /// Puts `node`, extracted into `tmp`, at `url`. An item already there is replaced, kept with the new one beside it
    /// under a new name, or left alone, as `answer` says. A folder dragged with an item inside it, and that item, are
    /// copied: moved, either would leave the other short, whichever Finder asks for first. The rest is moved, and what
    /// is left goes with the temporary folder.
    static func putInPlace(_ node: Node, of nodes: [Node], from tmp: String, at url: URL, answer: Dialogs.OverwriteMode) throws {
        let src = URL(fileURLWithPath: ArchiveWindowModel.extracted(node, in: tmp))
        var target = url
        if FileManager.default.fileExists(atPath: url.path) {
            switch answer {
            // What is replaced goes to the Trash, where it can be put back: it was deleted for good, folder and all
            case .overwrite: try Ops.moveToTrash(url)
            case .rename: target = URL(fileURLWithPath: uniquePath(url.path))
            case .skip, .cancel: return
            }
        }
        if nodes.contains(where: { holds($0, node) || holds(node, $0) }) {
            try FileManager.default.copyItem(at: src, to: target)
        } else {
            try FileManager.default.moveItem(at: src, to: target)
        }
    }

    /// The drag's questions, asked once for all its items with its first promise: whether to extract them to
    /// `destination`, and, when some are there already, what to do with those. Whether to go on.
    private func askAboutDrag(_ nodes: [Node], to destination: URL, from info: ArchiveInfo) -> Bool {
        if dragDecision == nil {
            let list = nodes.prefix(6).map { $0.name }.joined(separator: ", ") + (nodes.count > 6 ? " …" : "")
            let destName = destination.lastPathComponent
            let title = nodes.count == 1
                ? loc.t("drag_extract_confirm_single", nodes[0].name, destName)
                : loc.t("drag_extract_confirm_multiple", nodes.count, destName)
            dragDecision = Dialogs.confirm(
                title,
                loc.t("drag_extract_details", (info.path as NSString).lastPathComponent, AppInfo.abbreviate(destination.path), list),
                okTitle: loc.t("extract"))
            if dragDecision == true {
                var seen = Set<String>()
                let there = nodes.map(\.name).filter {
                    seen.insert($0).inserted && FileManager.default.fileExists(atPath: destination.appendingPathComponent($0).path)
                }
                dragOverwrite = there.isEmpty ? .overwrite : Dialogs.askOverwrite(existing: there, dest: destination.path)
            }
        }
        return dragDecision == true && dragOverwrite != .cancel
    }

    func filePromiseProvider(_ filePromiseProvider: NSFilePromiseProvider, fileNameForType fileType: String) -> String {
        (filePromiseProvider.userInfo as? Node)?.name ?? "file"
    }
    func operationQueue(for filePromiseProvider: NSFilePromiseProvider) -> OperationQueue { promiseQueue }

    func filePromiseProvider(
        _ filePromiseProvider: NSFilePromiseProvider, writePromiseTo url: URL, completionHandler: @escaping (Error?) -> Void
    ) {
        guard let node = filePromiseProvider.userInfo as? Node else { completionHandler(nil); return }
        let sem = DispatchSemaphore(value: 0)
        var error: Error?

        // The model is the main thread's: the archive is read there, where the drag's state is kept
        DispatchQueue.main.async { [self] in
            guard let info = model.info else { sem.signal(); return }
            let nodes = dragNodes.isEmpty ? [node] : dragNodes
            let destFolder = url.deletingLastPathComponent()

            guard askAboutDrag(nodes, to: destFolder, from: info) else { error = CocoaError(.userCancelled); sem.signal(); return }

            func moveIntoPlace() {
                guard let tmp = dragTempDir else { error = CocoaError(.fileNoSuchFile); sem.signal(); return }
                do {
                    try Self.putInPlace(node, of: nodes, from: tmp, at: url, answer: dragOverwrite ?? .overwrite)
                } catch let failure { error = failure }
                sem.signal()
            }

            if dragExtracted {
                if dragExtractOK { moveIntoPlace() } else { error = CocoaError(.userCancelled); sem.signal() }
                return
            }

            // First item: extract all dragged items to a temporary folder in one go
            let tmp = TempDirs.make("drag")
            dragTempDir = tmp
            dragExtracted = true
            let extraction = Ops.Extraction(info: info, names: ArchiveWindowModel.paths(for: nodes), dest: tmp)
            Ops.extract(extraction, password: model.password, host: view.window, quiet: true) { ok, pw in
                self.archive?.keep(pw)
                self.dragExtractOK = ok
                if ok { moveIntoPlace() } else { error = CocoaError(.userCancelled); sem.signal() }
            }
        }

        sem.wait()
        // Clean up the temporary folder once the last promise is fulfilled
        dragPending -= 1
        if dragPending <= 0, let tmp = dragTempDir {
            try? FileManager.default.removeItem(atPath: tmp)
            DispatchQueue.main.async { self.dragTempDir = nil }
        }
        completionHandler(error)
    }
}
