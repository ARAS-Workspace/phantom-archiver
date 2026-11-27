import AppKit

/// @witness ArchiveWindowDragTests
/// @witness ArchiveWindowDragTests.testADragBegunWhileAnotherIsKeptLeavesItsPromisesTheirOwn
@MainActor
final class DragOut {
    struct Item {
        let node: Node
        let drag: DragOut
    }

    private var nodes: [Node] = []
    private var pending = 0
    private var decision: Bool?
    private var overwrite: Dialogs.OverwriteMode?
    private var replaceable: Set<String> = []
    private var tempDir: String?
    private var extracted = false
    private var extractOK = false

    func begin(_ nodes: [Node]) {
        self.nodes = nodes
        pending = nodes.count
    }

    static func holds(_ folder: Node, _ item: Node) -> Bool { folder.isDir && item.path.hasPrefix(folder.path + "/") }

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
    private func ask(about nodes: [Node], to destination: URL, from info: ArchiveInfo) -> Bool {
        if decision == nil {
            let list = nodes.prefix(6).map { $0.name }.joined(separator: ", ") + (nodes.count > 6 ? " …" : "")
            let destName = destination.lastPathComponent
            let title: Phrase = nodes.count == 1
                ? .key("drag_extract_confirm_single", nodes[0].name, destName)
                : .key("drag_extract_confirm_multiple", nodes.count, destName)
            decision = Dialogs.confirm(
                title,
                .key("drag_extract_details", (info.path as NSString).lastPathComponent, AppInfo.abbreviate(destination.path), list),
                okTitle: .key("extract"))
            if decision == true {
                var seen = Set<String>()
                let there = nodes.map(ArchiveOutlineController.promisedName).filter {
                    seen.insert($0).inserted && FileManager.default.fileExists(atPath: destination.appendingPathComponent($0).path)
                }
                replaceable = Set(there.map { destination.appendingPathComponent($0).path })
                overwrite = there.isEmpty ? .overwrite : Dialogs.askOverwrite(existing: there, dest: destination.path)
            }
        }
        return decision == true && overwrite != .cancel
    }

    func write(_ node: Node, to url: URL, model: ArchiveWindowModel, host: NSWindow?, done: @escaping (Error?) -> Void) {
        guard let info = model.info else { return done(nil) }
        let nodes = nodes.isEmpty ? [node] : nodes
        guard ask(about: nodes, to: url.deletingLastPathComponent(), from: info) else { return done(CocoaError(.userCancelled)) }
        if extracted {
            return extractOK ? moveIntoPlace(node, of: nodes, at: url, done: done) : done(CocoaError(.userCancelled))
        }
        let tmp = TempDirs.make(.drag)
        tempDir = tmp
        extracted = true
        let extraction = Ops.Extraction(info: info, names: ArchiveWindowModel.paths(for: nodes), dest: tmp)
        Ops.extract(extraction, password: model.password, accepted: model.passwordAccepted, host: host, quiet: true) { ok, pw in
            model.keep(pw, accepted: ok)
            self.extractOK = ok
            if ok { self.moveIntoPlace(node, of: nodes, at: url, done: done) } else { done(CocoaError(.userCancelled)) }
        }
    }

    private func moveIntoPlace(_ node: Node, of nodes: [Node], at url: URL, done: (Error?) -> Void) {
        guard let tmp = tempDir else { return done(CocoaError(.fileNoSuchFile)) }
        let answer = replaceable.contains(url.path) ? overwrite ?? .overwrite : .rename
        do {
            try Self.putInPlace(node, of: nodes, from: tmp, at: url, answer: answer)
            if answer == .overwrite { replaceable.remove(url.path) }
            done(nil)
        } catch {
            done(error)
        }
    }

    func kept() {
        pending -= 1
        guard pending <= 0, let tmp = tempDir else { return }
        try? FileManager.default.removeItem(atPath: tmp)
        tempDir = nil
    }
}
