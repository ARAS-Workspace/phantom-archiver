import XCTest
@testable import PhantomArchiver

/// The commands an archive window enables in the File and View menus, on its toolbar and in its context menu, for
/// each state it can be in: no archive, an archive, a file or a folder selected in it, and a compressed tar, which
/// takes no additions or deletions; and that each surface runs the commands it sends. The window is never shown; the
/// archives are opened in it directly, and what is extracted is not revealed in Finder (RevealAfterExtract NO in the
/// argument domain).
@MainActor
final class ArchiveWindowCommandTests: XCTestCase {
    private var workspace: Workspace!
    private var savedArguments: [String: Any] = [:]

    override func setUpWithError() throws {
        workspace = try Workspace()
        let defaults = UserDefaults.standard
        savedArguments = defaults.volatileDomain(forName: UserDefaults.argumentDomain)
        defaults.removeVolatileDomain(forName: UserDefaults.argumentDomain)
        defaults.setVolatileDomain(savedArguments.merging(["RevealAfterExtract": "NO"]) { $1 }, forName: UserDefaults.argumentDomain)
        setDebugAnswers()
    }

    override func tearDown() {
        clearDebugAnswers()
        UserDefaults.standard.removeVolatileDomain(forName: UserDefaults.argumentDomain)
        UserDefaults.standard.setVolatileDomain(savedArguments, forName: UserDefaults.argumentDomain)
        workspace = nil
    }

    /// What every state enables (the search field included), what an open archive adds whatever is selected, and
    /// what a selection adds.
    private static let always: Set = ["openArchive", "newArchive", "search"]
    private static let archive = always.union([
        "extractHere", "extractToFolder", "extractTo", "testArchive", "showInfo", "expandAll", "collapseAll",
        "refresh", "revealArchive", "closeArchive",
    ])
    private static let selection: Set = ["extractSelectedHere", "extractSelectedTo", "openSelected"]

    /// The commands enabled in each state; every other command on the three surfaces is disabled.
    private static let enabled: [String: Set<String>] = [
        "no archive": always.union(["addFiles"]),
        "an archive": archive.union(["addFiles"]),
        "a file selected": archive.union(selection).union(["addFiles", "deleteSelected", "quickLook"]),
        "a folder selected": archive.union(selection).union(["addFiles", "deleteSelected"]),
        "a compressed tar with a file selected": archive.union(selection).union(["quickLook"]),
    ]

    /// The commands each surface offers.
    private static let surfaces: [String: Set<String>] = [
        "menu bar": archive.subtracting(["search"])
            .union(["extractSelectedHere", "extractSelectedTo", "addFiles", "deleteSelected", "quickLook"]),
        "toolbar": ["search", "extractTo", "extractHere", "extractToFolder", "testArchive", "addFiles", "deleteSelected", "showInfo",
                    "closeArchive"],
        "context menu": selection.union(["deleteSelected", "quickLook"]),
    ]

    /// Whether the window enables each command a surface offers, by its name: the File and View menus, the toolbar's
    /// buttons and the items of Extract's menu as AppKit asks the window for them, and the context menu. The search
    /// field, which is no command, is named "search".
    private func answers(_ controller: ArchiveWindow) throws -> [String: [String: Bool]] {
        let host = try XCTUnwrap(controller.host)
        func menuAnswers(_ items: [NSMenuItem]) -> [String: Bool] {
            var answers: [String: Bool] = [:]
            // The menus' other items (Open Recent, Close, the ones AppKit adds) are not the window's
            for item in items {
                if let command = Command(sender: item) { answers[command.rawValue] = host.validateMenuItem(item) }
            }
            return answers
        }
        let bar = try XCTUnwrap(NSApp.mainMenu?.items)
        var toolbarAnswers: [String: Bool] = [:]
        for item in try XCTUnwrap(controller.window?.toolbar).items {
            if let search = item as? NSSearchToolbarItem {
                toolbarAnswers["search"] = search.searchField.isEnabled
            } else if let command = Command(sender: item) {
                toolbarAnswers[command.rawValue] = host.validateToolbarItem(item)
            }
            // The button and its menu's item for one command must agree
            if let menu = (item as? NSMenuToolbarItem)?.menu { toolbarAnswers.merge(menuAnswers(menu.items)) { $0 && $1 } }
        }
        return [
            "menu bar": menuAnswers([1, 3].flatMap { bar[$0].submenu?.items ?? [] }),
            "toolbar": toolbarAnswers,
            "context menu": menuAnswers(controller.list.outline.menu?.items ?? []),
        ]
    }

    private func check(_ controller: ArchiveWindow, _ state: String,
                       file: StaticString = #filePath, line: UInt = #line) throws {
        let enabled = try XCTUnwrap(Self.enabled[state])
        for (surface, answered) in try answers(controller) {
            XCTAssertEqual(Set(answered.keys), Self.surfaces[surface], "\(surface) offers other commands", file: file, line: line)
            for (command, isEnabled) in answered.sorted(by: { $0.key < $1.key }) {
                XCTAssertEqual(isEnabled, enabled.contains(command), "\(state), \(surface): \(command)", file: file, line: line)
            }
        }
    }

    private func select(_ name: String, in controller: ArchiveWindow) throws {
        let outline = controller.list.outline
        let row = try XCTUnwrap((0..<outline.numberOfRows).first { (outline.item(atRow: $0) as? Node)?.name == name }, name)
        outline.selectRowIndexes(IndexSet(integer: row), byExtendingSelection: false)
    }

    private func opened(_ archive: String) throws -> ArchiveWindow {
        let controller = ArchiveWindow.make()
        addTeardownBlock { controller.close() }
        controller.open(archive)
        XCTAssertNotNil(controller.model.info, archive)
        return controller
    }

    func testEachStateEnablesTheCommandsItAllows() throws {
        let zip = workspace.path("pack.zip")
        update(zip, workspace.sources, SevenZipBridge.UpdateOptions(format: "zip"))
        let tar = workspace.path("pack.tar")
        update(tar, workspace.sources, SevenZipBridge.UpdateOptions(format: "tar"))
        let tgz = workspace.path("pack.tgz")
        update(tgz, [tar], SevenZipBridge.UpdateOptions(format: "gzip"))

        let empty = ArchiveWindow.make()
        defer { empty.close() }
        try check(empty, "no archive")
        let archive = try opened(zip)
        try check(archive, "an archive")
        try select("a.txt", in: archive)
        try check(archive, "a file selected")
        try select("sub", in: archive)
        try check(archive, "a folder selected")
        let compressedTar = try opened(tgz)
        try select("a.txt", in: compressedTar)
        try check(compressedTar, "a compressed tar with a file selected")
    }

    // MARK: Running the commands

    /// A ZIP of the sources in a folder of its own, so that what is extracted next to it stays apart.
    private func makeArchive(in folder: String) throws -> String {
        let archive = (try workspace.makeDirectory(folder) as NSString).appendingPathComponent("pack.zip")
        update(archive, workspace.sources, SevenZipBridge.UpdateOptions(format: "zip"))
        return archive
    }

    private func node(_ name: String, in controller: ArchiveWindow) throws -> Node {
        let outline = controller.list.outline
        return try XCTUnwrap((0..<outline.numberOfRows).compactMap { outline.item(atRow: $0) as? Node }.first { $0.name == name }, name)
    }

    private func menuItem(_ command: Command) throws -> NSMenuItem {
        let items = try XCTUnwrap(NSApp.mainMenu?.items).flatMap { $0.submenu?.items ?? [] }
        return try XCTUnwrap(items.first { Command(sender: $0) == command }, command.rawValue)
    }

    private func contextItem(_ command: Command, of controller: ArchiveWindow) throws -> NSMenuItem {
        try XCTUnwrap(controller.list.outline.menu?.items.first { Command(sender: $0) == command }, command.rawValue)
    }

    /// The item of the toolbar's Extract menu that runs `command`.
    private func extractItem(_ command: Command, of controller: ArchiveWindow) throws -> NSMenuItem {
        let menu = try XCTUnwrap(controller.window?.toolbar?.items.compactMap { $0 as? NSMenuToolbarItem }.first).menu
        return try XCTUnwrap(menu.items.first { Command(sender: $0) == command }, command.rawValue)
    }

    /// Runs the main run loop until the operations started have finished, as OperationCenter counts them; an operation
    /// reports and reveals before its count ends.
    private func waitForOperations(file: StaticString = #filePath, line: UInt = #line) {
        let deadline = Date(timeIntervalSinceNow: 60)
        while OperationCenter.running > 0, Date() < deadline { RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.05)) }
        XCTAssertEqual(OperationCenter.running, 0, "an operation did not finish", file: file, line: line)
    }

    /// The View menu's Expand All and Collapse All, and Refresh, which reads the archive again once it has changed.
    func testTheMenuRunsTheViewCommands() throws {
        let archive = try makeArchive(in: "view")
        let controller = try opened(archive)
        controller.host?.performCommand(try menuItem(.expandAll))
        XCTAssertTrue(controller.list.outline.isItemExpanded(try node("sub", in: controller)))
        controller.host?.performCommand(try menuItem(.collapseAll))
        XCTAssertFalse(controller.list.outline.isItemExpanded(try node("sub", in: controller)))
        try Data("new\n".utf8).write(to: workspace.url("new.txt"))
        update(archive, [workspace.path("new.txt")], SevenZipBridge.UpdateOptions(format: "zip"))
        controller.host?.performCommand(try menuItem(.refresh))
        XCTAssertEqual(controller.model.info?.entries.contains { $0.name == "new.txt" }, true)
    }

    /// The toolbar's Extract Here and Extract to Folder, from Extract's menu.
    func testTheToolbarExtracts() throws {
        let here = try opened(try makeArchive(in: "here"))
        here.host?.performCommand(try extractItem(.extractHere, of: here))
        waitForOperations()
        XCTAssertEqual(workspace.contents("here/sub/b.bin"), workspace.contents("src/sub/b.bin"))
        let folder = try opened(try makeArchive(in: "folder"))
        folder.host?.performCommand(try extractItem(.extractToFolder, of: folder))
        waitForOperations()
        XCTAssertEqual(workspace.contents("folder/pack/a.txt"), workspace.contents("src/a.txt"))
        XCTAssertFalse(workspace.exists("folder/a.txt"))
    }

    /// The File menu's Test reports through the debug answers; its Info opens the info panel, closed when the window
    /// comes up, and closes it again.
    func testTheMenuTestsTheArchiveAndOpensTheInfoPanel() throws {
        let controller = try opened(try makeArchive(in: "test"))
        let tested = try printed {
            controller.host?.performCommand(try menuItem(.testArchive))
            waitForOperations()
        }
        XCTAssertTrue(tested.hasPrefix(loc.t("test_passed_title") + ": "), tested)
        XCTAssertFalse(controller.showsInspector, "the panel came up open")
        controller.host?.performCommand(try menuItem(.showInfo))
        XCTAssertTrue(controller.showsInspector)
        controller.host?.performCommand(try menuItem(.showInfo))
        XCTAssertFalse(controller.showsInspector)
    }

    /// The context menu's Extract Selected Here takes the selection alone, and Delete from Archive removes it once
    /// PHANTOM_ARCHIVER_DEBUG_CONFIRM has confirmed.
    func testTheContextMenuExtractsAndDeletesTheSelection() throws {
        let controller = try opened(try makeArchive(in: "context"))
        try select("a.txt", in: controller)
        controller.host?.performCommand(try contextItem(.extractSelectedHere, of: controller))
        waitForOperations()
        XCTAssertEqual(workspace.contents("context/a.txt"), workspace.contents("src/a.txt"))
        XCTAssertFalse(workspace.exists("context/sub"))
        try select("a.txt", in: controller)
        controller.host?.performCommand(try contextItem(.deleteSelected, of: controller))
        waitForOperations()
        XCTAssertEqual(controller.model.info?.entries.map(\.name).contains("a.txt"), false)
    }

    /// A file and a folder of one name are two rows, but 7-Zip deletes by name, and the file's name selects the folder
    /// and everything in it too: deleting the file is refused, and says why, where it took the folder's items with it.
    func testDeletingAFileThatSharesAFoldersNameIsRefusedIsAKnownIssue() throws {
        let zip = workspace.path("shared.zip")
        try HostileArchive.zip([.file("a", "file"), .file("a/b.txt", "inner"), .file("c.txt")]).write(to: URL(fileURLWithPath: zip))
        let controller = try opened(zip)
        let outline = controller.list.outline
        outline.expandItem(nil, expandChildren: true)
        let file = try XCTUnwrap((0..<outline.numberOfRows).first {
            guard let node = outline.item(atRow: $0) as? Node else { return false }
            return node.path == "a" && !node.isDir
        })
        outline.selectRowIndexes(IndexSet(integer: file), byExtendingSelection: false)
        let told = printed {
            controller.host?.performCommand(try? menuItem(.deleteSelected))
            waitForOperations()
        }
        XCTExpectFailure("the file's name deletes the folder too")
        XCTAssertTrue(told.contains(loc.t("delete_shared_name", "a")), told)
        let left = try SevenZipBridge.list(zip, password: nil).get().items.map(\.path).sorted()
        XCTAssertEqual(left, ["a", "a/b.txt", "c.txt"])

        // Chosen with its folder, the file goes with the folder, as asked
        let rows = (0..<outline.numberOfRows).filter { (outline.item(atRow: $0) as? Node)?.path == "a" }
        outline.selectRowIndexes(IndexSet(rows), byExtendingSelection: false)
        let both = printed {
            controller.host?.performCommand(try? menuItem(.deleteSelected))
            waitForOperations()
        }
        XCTAssertFalse(both.contains(loc.t("delete_shared_name", "a")), both)
        XCTAssertEqual(try SevenZipBridge.list(zip, password: nil).get().items.map(\.path), ["c.txt"])
    }
}
