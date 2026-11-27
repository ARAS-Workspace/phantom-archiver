import XCTest
@testable import PhantomArchiver

/// Items dragged out of an archive window to Finder, as file promises Finder asks the window to keep. A drag asks once
/// and extracts once, whatever the number of items; a cancelled one writes nothing; an encrypted archive asks for its
/// password once. The drag is set up as AppKit sets it up, through the outline's delegate, and each promise is kept on
/// the window's promise queue, as Finder has it kept, into a folder of the test's own. The questions go to a
/// prompter of the test's own, which says yes or no and writes down what it was asked.
@MainActor
final class ArchiveWindowDragTests: XCTestCase {
    /// Answers a confirmation with `yes`, a password with "pw" and an overwrite question with `overwrite`, and keeps
    /// what it was asked, in order.
    private final class Answering: Prompter {
        private let yes: Bool
        private let overwrite: Dialogs.OverwriteMode
        private(set) var asked: [String] = []

        init(yes: Bool = true, overwrite: Dialogs.OverwriteMode = .cancel) {
            self.yes = yes
            self.overwrite = overwrite
        }

        func ask(_ question: Question) -> Answer {
            asked.append(question.title.read(loc))
            return Answer(button: yes ? 0 : 1)
        }

        func report(_ report: Report) { asked.append("report: \(report.detail)") }

        func askPassword(archiveName: String, wrong: Bool) -> String? {
            asked.append("password")
            return "pw"
        }

        func askOverwrite(existing: [String], dest: String) -> Dialogs.OverwriteMode {
            asked.append("overwrite \(existing.sorted())")
            return overwrite
        }

        func choose(_ panel: Panel) -> [URL] { [] }
        func open(_ url: URL) {}
        func createArchive(_ form: CompressFormModel, on host: NSWindow?, completion: @escaping (CompressOptions?) -> Void) {
            asked.append("create archive")
            completion(nil)
        }
    }

    private var workspace: Workspace!

    override func setUpWithError() throws {
        workspace = try Workspace()
        for (name, size) in [("src/a.txt", 100), ("src/dir/b.txt", 200), ("src/dir/c.txt", 300)] {
            try FileManager.default.createDirectory(at: workspace.url(name).deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data(repeating: 65, count: size).write(to: workspace.url(name))
        }
    }

    override func tearDown() {
        try? FileManager.default.removeItem(atPath: Ops.testTrash)
        workspace = nil
    }

    /// A ZIP of a.txt (100 B) and dir/ holding b.txt (200 B) and c.txt (300 B), open in a window no one sees.
    private func opened(password: String? = nil) throws -> ArchiveWindow {
        let archive = workspace.path(password == nil ? "drag.zip" : "locked.zip")
        var options = SevenZipBridge.CreateOptions(format: "zip")
        options.password = password
        options.zipAES256 = password != nil
        create(archive, [workspace.path("src/a.txt"), workspace.path("src/dir")], options)
        let controller = ArchiveWindow.make()
        controller.open(archive)
        XCTAssertNotNil(controller.model.info)
        addTeardownBlock { controller.close() }
        return controller
    }

    private func folder() throws -> URL {
        URL(fileURLWithPath: try workspace.makeDirectory("out-\(UUID().uuidString)"))
    }

    /// Drags the items at `paths` to `destination` and keeps every promise, as Finder does once the user drops them:
    /// what each promise ended with, by path ("ok", or the error's code).
    private func drag(_ paths: [String], from controller: ArchiveWindow, to destination: URL,
                      answering prompter: Answering) throws -> [String: String] {
        var results: [String: String] = [:]
        try withPrompter(prompter) {
            results = keep(try begin(paths, from: controller), of: controller, to: destination)
        }
        return results
    }

    /// A drag of `paths` begun as AppKit begins one: the list gives each item's pasteboard writer, then is told the drag
    /// has begun with the items it gave writers for.
    private func begin(_ paths: [String], from controller: ArchiveWindow) throws -> [(Node, NSFilePromiseProvider)] {
        let list = controller.list!
        let outline = list.outline
        outline.expandItem(nil, expandChildren: true)
        let shown = (0..<outline.numberOfRows).compactMap { outline.item(atRow: $0) as? Node }
        let nodes = try paths.map { path in try XCTUnwrap(shown.first { $0.path == path }, path) }
        let promises = try nodes.map { node in
            (node, try XCTUnwrap(list.outlineView(outline, pasteboardWriterForItem: node) as? NSFilePromiseProvider, node.path))
        }
        list.outlineView(outline, draggingSession: NSDraggingSession(), willBeginAt: .zero, forItems: nodes)
        return promises
    }

    /// Keeps `promises` into `destination` as AppKit keeps them, on the provider's queue, off the main thread, while the
    /// main run loop turns, then lets what the last one handed to the main thread run; each item's path maps to "ok" or
    /// its error's code.
    private func keep(_ promises: [(Node, NSFilePromiseProvider)], of controller: ArchiveWindow,
                      to destination: URL) -> [String: String] {
        let list = controller.list!
        var results: [String: String] = [:]
        let lock = NSLock()
        for (node, provider) in promises {
            let url = destination.appendingPathComponent(list.filePromiseProvider(provider, fileNameForType: provider.fileType))
            nonisolated(unsafe) let (keeper, promise) = (list, provider)
            let path = node.path
            list.promiseQueue.addOperation {
                keeper.filePromiseProvider(promise, writePromiseTo: url) { error in
                    lock.withLock { results[path] = error.map { "\(($0 as NSError).code)" } ?? "ok" }
                }
            }
        }
        let end = Date(timeIntervalSinceNow: 30)
        while lock.withLock({ results.count < promises.count }), Date() < end {
            RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.05))
        }
        XCTAssertEqual(lock.withLock { results.count }, promises.count, "the promises were not all kept")
        XCTAssertTrue(Hosting.drainLater(), "what the promises handed to the main thread did not run")
        return lock.withLock { results }
    }

    /// The files under `folder` by path, a folder ending in "/", each file with its size.
    private func contents(_ folder: URL) -> [String] {
        let root = folder.resolvingSymlinksInPath().path
        return (FileManager.default.subpaths(atPath: root) ?? []).sorted().map { path in
            let full = (root as NSString).appendingPathComponent(path)
            var isFolder: ObjCBool = false
            FileManager.default.fileExists(atPath: full, isDirectory: &isFolder)
            return isFolder.boolValue ? path + "/" : "\(path) \(FileManager.default.contents(atPath: full)?.count ?? -1)"
        }
    }

    /// The temporary folders drags extract into, which go once the last promise is kept.
    private func dragFolders() -> Set<String> {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: FileManager.default.temporaryDirectory.path)) ?? []
        return Set(names.filter { $0.hasPrefix("drag-") })
    }

    func testAFewItemsAskOnceAndArrive() throws {
        let controller = try opened()
        let destination = try folder()
        let before = dragFolders()
        let prompter = Answering()
        let results = try drag(["a.txt", "dir/b.txt"], from: controller, to: destination, answering: prompter)
        XCTAssertEqual(results, ["a.txt": "ok", "dir/b.txt": "ok"])
        XCTAssertEqual(prompter.asked, [loc.t("drag_extract_confirm_multiple", 2, destination.lastPathComponent)])
        XCTAssertEqual(contents(destination), ["a.txt 100", "b.txt 200"])
        XCTAssertEqual(dragFolders().subtracting(before), [], "the temporary folder stays")
    }

    /// A drag begun on the list while another's promises are still being kept leaves those promises their own items,
    /// answer and extraction: the first drag's last item arrives from its own extraction without a second question, and
    /// no temporary folder stays. The drag lived in the list, so a second one took its place: the first's last promise
    /// asked again and extracted anew, and the first extraction's folder was left behind.
    func testADragBegunWhileAnotherIsKeptLeavesItsPromisesTheirOwn() throws {
        let controller = try opened()
        let destination = try folder()
        let before = dragFolders()
        let prompter = Answering()
        try withPrompter(prompter) {
            let first = try begin(["a.txt", "dir/b.txt"], from: controller)
            XCTAssertEqual(keep([first[0]], of: controller, to: destination), ["a.txt": "ok"])
            _ = try begin(["dir/b.txt"], from: controller)
            XCTAssertEqual(keep([first[1]], of: controller, to: destination), ["dir/b.txt": "ok"])
        }
        XCTAssertEqual(prompter.asked, [loc.t("drag_extract_confirm_multiple", 2, destination.lastPathComponent)])
        XCTAssertEqual(contents(destination), ["a.txt 100", "b.txt 200"])
        XCTAssertEqual(dragFolders().subtracting(before), [], "a temporary folder stays")
    }

    func testACancelledDragWritesNothing() throws {
        let controller = try opened()
        let destination = try folder()
        let prompter = Answering(yes: false)
        let results = try drag(["a.txt", "dir"], from: controller, to: destination, answering: prompter)
        let cancelled = "\(CocoaError.Code.userCancelled.rawValue)"
        XCTAssertEqual(results, ["a.txt": cancelled, "dir": cancelled])
        XCTAssertEqual(prompter.asked.count, 1)
        XCTAssertEqual(contents(destination), [])
    }

    /// Each drag asks for itself, once, and a folder arrives with what it holds.
    func testEachDragAsksAgain() throws {
        let controller = try opened()
        let drags = [(["dir"], ["dir/", "dir/b.txt 200", "dir/c.txt 300"]), (["a.txt", "dir/c.txt"], ["a.txt 100", "c.txt 300"])]
        for (paths, expected) in drags {
            let destination = try folder()
            let prompter = Answering()
            _ = try drag(paths, from: controller, to: destination, answering: prompter)
            XCTAssertEqual(prompter.asked.count, 1, "\(paths)")
            XCTAssertEqual(contents(destination), expected)
        }
    }

    /// The items are extracted in one go: an encrypted archive asks for its password once, for two items.
    func testAnEncryptedArchiveAsksItsPasswordOnce() throws {
        let controller = try opened(password: "pw")
        let destination = try folder()
        let prompter = Answering()
        let results = try drag(["a.txt", "dir/b.txt"], from: controller, to: destination, answering: prompter)
        XCTAssertEqual(results, ["a.txt": "ok", "dir/b.txt": "ok"])
        XCTAssertEqual(prompter.asked, [loc.t("drag_extract_confirm_multiple", 2, destination.lastPathComponent), "password"])
        XCTAssertEqual(contents(destination), ["a.txt 100", "b.txt 200"])
        // The window keeps the password for what comes next
        let again = Answering()
        let second = try folder()
        XCTAssertEqual(try drag(["a.txt"], from: controller, to: second, answering: again), ["a.txt": "ok"])
        XCTAssertEqual(again.asked, [loc.t("drag_extract_confirm_single", "a.txt", second.lastPathComponent)])
    }

    /// Items dragged out of a downloaded archive arrive with its quarantine, moved or copied into place, so what comes
    /// out of it still meets Gatekeeper.
    func testItemsDraggedOutOfADownloadedArchiveCarryItsQuarantine() throws {
        let controller = try opened()
        let quarantine = Data("0083;66f1a2b3;Safari;".utf8)
        let archive = try XCTUnwrap(controller.model.archivePath)
        _ = quarantine.withUnsafeBytes { setxattr(archive, "com.apple.quarantine", $0.baseAddress, quarantine.count, 0, 0) }
        let destination = try folder()
        // A folder and a file in it are copied into place, the rest moved
        let results = try drag(["a.txt", "dir", "dir/c.txt"], from: controller, to: destination, answering: Answering())
        XCTAssertEqual(results, ["a.txt": "ok", "dir": "ok", "dir/c.txt": "ok"])
        for item in ["a.txt", "dir", "dir/b.txt", "c.txt"] {
            XCTAssertEqual(Quarantine.value(of: destination.appendingPathComponent(item).path), quarantine, item)
        }
    }

    /// A folder dragged with a file inside it arrives with what it holds, and the file arrives beside it, as Finder
    /// copies a folder and an item in it, whichever Finder asks for first. The file's promise failed (no such file):
    /// the folder had taken it along.
    func testAFolderAndAFileInItBothArrive() throws {
        let controller = try opened()
        for paths in [["dir", "dir/b.txt"], ["dir/b.txt", "dir"]] {
            let destination = try folder()
            let results = try drag(paths, from: controller, to: destination, answering: Answering())
            XCTAssertEqual(results, ["dir": "ok", "dir/b.txt": "ok"], "\(paths)")
            XCTAssertEqual(contents(destination), ["b.txt 200", "dir/", "dir/b.txt 200", "dir/c.txt 300"], "\(paths)")
        }
    }

    /// An item whose name climbs out ("dir/../../x.txt") is the archive's own item, which 7-Zip writes as "dir/x.txt",
    /// never a file of the same name outside the temporary folder: the drag took the path from the raw name and moved
    /// a local file the archive pointed at into the destination.
    func testANameThatClimbsOutBringsTheArchivesItem() throws {
        let victimName = "victim-\(UUID().uuidString).txt"
        let victim = FileManager.default.temporaryDirectory.appendingPathComponent(victimName)
        try Data("local".utf8).write(to: victim)
        defer { try? FileManager.default.removeItem(at: victim) }
        let archive = workspace.path("climb.zip")
        try HostileArchive.zip([.file("dir/../../\(victimName)", "archived")]).write(to: URL(fileURLWithPath: archive))
        let controller = ArchiveWindow.make()
        addTeardownBlock { controller.close() }
        controller.open(archive)
        let destination = try folder()
        let results = try drag(["dir/../../\(victimName)"], from: controller, to: destination, answering: Answering())
        XCTAssertEqual(results.values.first, "ok")
        XCTAssertEqual(try? String(contentsOf: victim, encoding: .utf8), "local", "the local file was taken")
        XCTAssertEqual(try? String(contentsOf: destination.appendingPathComponent(victimName), encoding: .utf8), "archived")
    }

    /// A destination holding a.txt (3 B) and a folder dir with old.txt in it, which the archive does not have.
    private func crowded() throws -> URL {
        let destination = try folder()
        try Data("old".utf8).write(to: destination.appendingPathComponent("a.txt"))
        try FileManager.default.createDirectory(at: destination.appendingPathComponent("dir"), withIntermediateDirectories: true)
        try Data("old".utf8).write(to: destination.appendingPathComponent("dir/old.txt"))
        return destination
    }

    /// Items already at the destination are asked about once, together, before anything is extracted, and Cancel
    /// leaves the destination as it was. They were replaced without a word: the 3-byte a.txt by the archive's, and the
    /// folder dir together with old.txt.
    func testItemsAlreadyThereAreAskedAboutOnce() throws {
        let controller = try opened()
        let destination = try crowded()
        let prompter = Answering(overwrite: .cancel)
        let results = try drag(["a.txt", "dir", "dir/c.txt"], from: controller, to: destination, answering: prompter)
        let cancelled = "\(CocoaError.Code.userCancelled.rawValue)"
        XCTAssertEqual(results, ["a.txt": cancelled, "dir": cancelled, "dir/c.txt": cancelled])
        XCTAssertEqual(prompter.asked, [loc.t("drag_extract_confirm_multiple", 3, destination.lastPathComponent),
                                        "overwrite [\"a.txt\", \"dir\"]"])
        XCTAssertEqual(Set(contents(destination)), ["a.txt 3", "dir/", "dir/old.txt 3"])
    }

    /// Replace puts the archive's items in place of those there, as Finder's Replace does; Keep Both puts them beside
    /// under a new name; Skip leaves those there alone. An item not there arrives whatever the answer.
    func testReplaceKeepBothAndSkip() throws {
        let controller = try opened()
        let expected: [(Dialogs.OverwriteMode, Set<String>)] = [
            (.overwrite, ["a.txt 100", "c.txt 300", "dir/", "dir/b.txt 200", "dir/c.txt 300"]),
            (.rename, ["a.txt 3", "a 2.txt 100", "c.txt 300", "dir/", "dir/old.txt 3", "dir 2/", "dir 2/b.txt 200", "dir 2/c.txt 300"]),
            (.skip, ["a.txt 3", "c.txt 300", "dir/", "dir/old.txt 3"]),
        ]
        for (answer, after) in expected {
            let destination = try crowded()
            let prompter = Answering(overwrite: answer)
            let results = try drag(["a.txt", "dir", "dir/c.txt"], from: controller, to: destination, answering: prompter)
            XCTAssertEqual(results, ["a.txt": "ok", "dir": "ok", "dir/c.txt": "ok"], "\(answer)")
            XCTAssertEqual(Set(contents(destination)), after, "\(answer)")
        }
        // What Replace replaced went to the Trash, folder and all, where it can be put back: it was deleted for good
        let trashed = (FileManager.default.subpaths(atPath: Ops.testTrash) ?? []).sorted()
        XCTAssertTrue(trashed.contains("a.txt") && trashed.contains("dir/old.txt"), "\(trashed)")
    }

    /// An archive holding a/readme.txt ("first") and b/readme.txt ("second"), open in a window no one sees.
    private func twoOfOneName() throws -> ArchiveWindow {
        let archive = workspace.path("same.zip")
        try HostileArchive.zip([.file("a/readme.txt", "first"), .file("b/readme.txt", "second")]).write(to: URL(fileURLWithPath: archive))
        let controller = ArchiveWindow.make()
        addTeardownBlock { controller.close() }
        controller.open(archive)
        return controller
    }

    /// The files in `folder` by name, each with its text.
    private func texts(_ folder: URL) -> [String: String] {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
        return Dictionary(uniqueKeysWithValues: names.map { name in
            (name, (try? String(contentsOf: folder.appendingPathComponent(name), encoding: .utf8)) ?? "")
        })
    }

    /// Two items of one name, from two folders, dragged together where neither is: both arrive, one beside the other
    /// under the name Keep Both gives, and nothing goes to the Trash. The second promise found the first one's file in
    /// its place and replaced it, Replace being the answer when nothing was there to ask about.
    func testItemsOfOneNameAllArrive() throws {
        let controller = try twoOfOneName()
        let destination = try folder()
        let prompter = Answering()
        let results = try drag(["a/readme.txt", "b/readme.txt"], from: controller, to: destination, answering: prompter)
        XCTAssertEqual(results, ["a/readme.txt": "ok", "b/readme.txt": "ok"])
        XCTAssertEqual(prompter.asked, [loc.t("drag_extract_confirm_multiple", 2, destination.lastPathComponent)])
        let arrived = texts(destination)
        XCTAssertEqual(arrived.keys.sorted(), ["readme 2.txt", "readme.txt"])
        XCTAssertEqual(Set(arrived.values), ["first", "second"])
        XCTAssertFalse(FileManager.default.fileExists(atPath: Ops.testTrash), "something went to the Trash")
    }

    /// The answer about an item already there is for that item alone: Replace puts one of the two in its place and the
    /// other beside it, Skip leaves it alone, Keep Both puts both beside it, and only what was there goes to the Trash.
    /// The second promise of a Replace took the first one's file for the item asked about and sent it to the Trash.
    func testTheAnswerIsForWhatWasThere() throws {
        struct Expected {
            let answer: Dialogs.OverwriteMode
            let names: [String]
            let values: Set<String>
        }
        let controller = try twoOfOneName()
        let expected = [
            Expected(answer: .overwrite, names: ["readme 2.txt", "readme.txt"], values: ["first", "second"]),
            Expected(answer: .skip, names: ["readme.txt"], values: ["old"]),
            Expected(answer: .rename, names: ["readme 2.txt", "readme 3.txt", "readme.txt"], values: ["old", "first", "second"]),
        ]
        for item in expected {
            let answer = item.answer
            try? FileManager.default.removeItem(atPath: Ops.testTrash)
            let destination = try folder()
            try Data("old".utf8).write(to: destination.appendingPathComponent("readme.txt"))
            let prompter = Answering(overwrite: answer)
            let results = try drag(["a/readme.txt", "b/readme.txt"], from: controller, to: destination, answering: prompter)
            XCTAssertEqual(results, ["a/readme.txt": "ok", "b/readme.txt": "ok"], "\(answer)")
            XCTAssertEqual(prompter.asked.last, "overwrite [\"readme.txt\"]", "\(answer)")
            let arrived = texts(destination)
            XCTAssertEqual(arrived.keys.sorted(), item.names, "\(answer)")
            XCTAssertEqual(Set(arrived.values), item.values, "\(answer)")
            let trashed = texts(URL(fileURLWithPath: Ops.testTrash))
            XCTAssertEqual(trashed, answer == .overwrite ? ["readme.txt": "old"] : [:], "\(answer)")
        }
    }

    /// A folder named "..", which an entry climbing out ("dir/../../x.txt") puts in the list, reaches the destination
    /// under the name 7-Zip writes it as, "dir", so the folder above the destination is never taken for it; ".." at the
    /// top, which stands for the archive's top, is not dragged at all. The promise was named "..", which is always
    /// there: the drag asked whether to replace "..", and with Replace failed to write anything.
    func testAFolderThatClimbsIsGivenTheNameItIsWrittenAs() throws {
        let archive = workspace.path("climbing.zip")
        try HostileArchive.zip([.file("dir/../../x.txt", "archived"), .file("../top.txt", "top")]).write(to: URL(fileURLWithPath: archive))
        let controller = ArchiveWindow.make()
        addTeardownBlock { controller.close() }
        controller.open(archive)
        let destination = try folder()
        let prompter = Answering(overwrite: .overwrite)
        let results = try drag(["dir/.."], from: controller, to: destination, answering: prompter)
        XCTAssertEqual(results, ["dir/..": "ok"])
        XCTAssertEqual(prompter.asked.filter { $0.hasPrefix("overwrite") }, [])
        XCTAssertEqual(contents(destination), ["dir/", "dir/x.txt 8"])
        XCTAssertTrue(FileManager.default.fileExists(atPath: archive), "the folder above the destination went")

        let list = try XCTUnwrap(controller.list)
        let shown = (0..<list.outline.numberOfRows).compactMap { list.outline.item(atRow: $0) as? Node }
        let top = try XCTUnwrap(shown.first { $0.path == ".." })
        XCTAssertNil(list.outlineView(list.outline, pasteboardWriterForItem: top))
    }
}
