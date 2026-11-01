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
        dragNodes = draggedItems.compactMap { $0 as? Node }
        dragDecision = nil
        dragTempDir = nil
        dragExtracted = false
        dragExtractOK = false
        dragPending = dragNodes.count
    }

    func outlineView(_ outlineView: NSOutlineView, pasteboardWriterForItem item: Any) -> NSPasteboardWriting? {
        guard let node = item as? Node, !Self.promisedName(node).isEmpty else { return nil }
        let type: String
        if node.isDir {
            type = UTType.folder.identifier
        } else {
            type = UTType(filenameExtension: (node.name as NSString).pathExtension)?.identifier ?? UTType.data.identifier
        }
        let provider = NSFilePromiseProvider(fileType: type, delegate: self)
        provider.userInfo = node
        return provider
    }
}

/// @witness ArchiveWindowDragTests
/// @witness ArchiveWindowDragTests.testItemsDraggedOutOfADownloadedArchiveCarryItsQuarantine
/// @witness ArchiveWindowDragTests.testAnEncryptedArchiveAsksItsPasswordOnce
/// @witness ArchiveWindowDragTests.testANameThatClimbsOutBringsTheArchivesItem
extension ArchiveOutlineController: NSFilePromiseProviderDelegate {
    static func holds(_ folder: Node, _ item: Node) -> Bool { folder.isDir && item.path.hasPrefix(folder.path + "/") }

    /// @witness ArchiveWindowDragTests.testAFolderThatClimbsIsGivenTheNameItIsWrittenAs
    static func promisedName(_ node: Node) -> String {
        (ArchiveWindowModel.extracted(node, in: "") as NSString).lastPathComponent
    }

    /// @witness ArchiveWindowDragTests.testReplaceKeepBothAndSkip
    /// @witness ArchiveWindowDragTests.testAFolderAndAFileInItBothArrive
    static func putInPlace(_ node: Node, of nodes: [Node], from tmp: String, at url: URL, answer: Dialogs.OverwriteMode) throws {
        let src = URL(fileURLWithPath: ArchiveWindowModel.extracted(node, in: tmp))
        var target = url
        if FileManager.default.fileExists(atPath: url.path) {
            switch answer {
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

    /// @witness ArchiveWindowDragTests.testAFewItemsAskOnceAndArrive
    /// @witness ArchiveWindowDragTests.testEachDragAsksAgain
    /// @witness ArchiveWindowDragTests.testItemsAlreadyThereAreAskedAboutOnce
    /// @witness ArchiveWindowDragTests.testACancelledDragWritesNothing
    /// @witness ArchiveWindowDragTests.testTheAnswerIsForWhatWasThere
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
                let there = nodes.map(Self.promisedName).filter {
                    seen.insert($0).inserted && FileManager.default.fileExists(atPath: destination.appendingPathComponent($0).path)
                }
                dragReplaceable = Set(there.map { destination.appendingPathComponent($0).path })
                dragOverwrite = there.isEmpty ? .overwrite : Dialogs.askOverwrite(existing: there, dest: destination.path)
            }
        }
        return dragDecision == true && dragOverwrite != .cancel
    }

    func filePromiseProvider(_ filePromiseProvider: NSFilePromiseProvider, fileNameForType fileType: String) -> String {
        (filePromiseProvider.userInfo as? Node).map(Self.promisedName) ?? "file"
    }
    func operationQueue(for filePromiseProvider: NSFilePromiseProvider) -> OperationQueue { promiseQueue }

    func filePromiseProvider(
        _ filePromiseProvider: NSFilePromiseProvider, writePromiseTo url: URL, completionHandler: @escaping (Error?) -> Void
    ) {
        guard let node = filePromiseProvider.userInfo as? Node else { completionHandler(nil); return }
        let sem = DispatchSemaphore(value: 0)
        var error: Error?

        MainLoop.later { [self] in
            guard let info = model.info else { sem.signal(); return }
            let nodes = dragNodes.isEmpty ? [node] : dragNodes
            let destFolder = url.deletingLastPathComponent()

            guard askAboutDrag(nodes, to: destFolder, from: info) else { error = CocoaError(.userCancelled); sem.signal(); return }

            func moveIntoPlace() {
                guard let tmp = dragTempDir else { error = CocoaError(.fileNoSuchFile); sem.signal(); return }
                let answer = dragReplaceable.contains(url.path) ? dragOverwrite ?? .overwrite : .rename
                do {
                    try Self.putInPlace(node, of: nodes, from: tmp, at: url, answer: answer)
                    if answer == .overwrite { dragReplaceable.remove(url.path) }
                } catch let failure { error = failure }
                sem.signal()
            }

            if dragExtracted {
                if dragExtractOK { moveIntoPlace() } else { error = CocoaError(.userCancelled); sem.signal() }
                return
            }

            let tmp = TempDirs.make(.drag)
            dragTempDir = tmp
            dragExtracted = true
            let extraction = Ops.Extraction(info: info, names: ArchiveWindowModel.paths(for: nodes), dest: tmp)
            Ops.extract(extraction, password: model.password, accepted: model.passwordAccepted, host: view.window, quiet: true) { ok, pw in
                self.model.keep(pw, accepted: ok)
                self.dragExtractOK = ok
                if ok { moveIntoPlace() } else { error = CocoaError(.userCancelled); sem.signal() }
            }
        }

        sem.wait()
        dragPending -= 1
        if dragPending <= 0, let tmp = dragTempDir {
            try? FileManager.default.removeItem(atPath: tmp)
            MainLoop.later { self.dragTempDir = nil }
        }
        completionHandler(error)
    }
}
