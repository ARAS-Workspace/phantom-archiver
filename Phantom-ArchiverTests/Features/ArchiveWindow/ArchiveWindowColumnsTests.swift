import AppKit
import UniformTypeIdentifiers
import XCTest
@testable import PhantomArchiver

/// The archive window's column view, as Finder's: the folder shown in the first column and each folder chosen in the
/// next, a file's facts in a column of their own, the selection reaching the model as the list's does, a double click
/// opening a file or going into a folder, the selected items' commands, a search shown in the list, the view chosen shown
/// in the View menu and the toolbar, and remembered outside a test run. The windows are never shown; questions get the
/// debug answers, and what is extracted is not revealed in Finder (RevealAfterExtract NO in the argument domain).
@MainActor
final class ArchiveWindowColumnsTests: XCTestCase {
    private var workspace: Workspace!
    private var store: UserDefaults?
    private var savedArguments: [String: Any] = [:]

    override func setUpWithError() throws {
        workspace = try Workspace()
        store = ArchiveWindow.viewModeStore
        let defaults = UserDefaults.standard
        savedArguments = defaults.volatileDomain(forName: UserDefaults.argumentDomain)
        defaults.removeVolatileDomain(forName: UserDefaults.argumentDomain)
        defaults.setVolatileDomain(savedArguments.merging(["RevealAfterExtract": "NO"]) { $1 }, forName: UserDefaults.argumentDomain)
        setDebugAnswers()
    }

    override func tearDown() {
        clearDebugAnswers()
        ArchiveWindow.viewModeStore = store
        UserDefaults.standard.removeVolatileDomain(forName: UserDefaults.argumentDomain)
        UserDefaults.standard.setVolatileDomain(savedArguments, forName: UserDefaults.argumentDomain)
        workspace = nil
    }

    /// A window, unseen, showing columns, with a ZIP of the sources then opened in it (a.txt and sub/ with b.bin and a
    /// Turkish name).
    private func shown() throws -> ArchiveWindow {
        let archive = ArchiveWindow.make()
        addTeardownBlock { archive.close() }
        archive.show()
        archive.perform(.viewAsColumns)
        let path = workspace.path("pack.zip")
        create(path, workspace.sources, SevenZipBridge.CreateOptions(format: "zip"))
        archive.open(path)
        XCTAssertNotNil(archive.model.info)
        return archive
    }

    /// The names `column` of the browser shows, counted from the item the browser holds for it: a browser left holding
    /// an earlier tree is read as it stands, not past its end.
    private func names(in column: Int, of archive: ArchiveWindow) -> [String] {
        let browser = archive.columns.browser
        let parent = browser.parentForItems(inColumn: column)
        let count = archive.columns.browser(browser, numberOfChildrenOfItem: parent)
        return (0..<count).compactMap { (browser.item(atRow: $0, inColumn: column) as? Node)?.name }
    }

    /// Selects `name` in `column` as a click does: the browser selects it and sends its action.
    private func select(_ name: String, in column: Int, of archive: ArchiveWindow) throws {
        let row = try XCTUnwrap(names(in: column, of: archive).firstIndex(of: name), name)
        archive.columns.browser.selectRowIndexes([row], inColumn: column)
        archive.columns.selectionChanged()
    }

    private func node(_ path: String, in archive: ArchiveWindow) throws -> Node {
        let folder = (path as NSString).deletingLastPathComponent
        let parent = try XCTUnwrap(folder.isEmpty ? archive.model.root : archive.model.node(at: folder))
        return try XCTUnwrap(parent.children.first { $0.name == (path as NSString).lastPathComponent }, path)
    }

    /// The first column shows the folder of the archive opened, a folder chosen opens its own beside it, and what is
    /// chosen is the window's selection: the status line and the path bar follow it, and the list's once the list is
    /// shown again.
    func testTheColumnsShowTheFolderAndASelectionReachesTheModel() throws {
        let archive = try shown()
        XCTAssertTrue(archive.model.showsColumns)
        XCTAssertTrue(Hosting.eventually { archive.columns.browser.window === archive.window }, "the columns are not in the window")
        XCTAssertEqual(names(in: 0, of: archive), archive.model.folder.children.map(\.name))
        try select("sub", in: 0, of: archive)
        XCTAssertEqual(archive.model.selection.map(\.path), ["sub"])
        XCTAssertEqual(names(in: 1, of: archive), try node("sub", in: archive).children.map(\.name))
        try select("b.bin", in: 1, of: archive)
        XCTAssertEqual(archive.model.selection.map(\.path), ["sub/b.bin"])
        XCTAssertEqual(archive.model.pathNodes.map(\.path), ["", "sub", "sub/b.bin"])
        let size = Fmt.size(try node("sub/b.bin", in: archive).totalSize)
        XCTAssertTrue(archive.model.status(loc).hasPrefix(loc.t("status_selection", 1, size)), archive.model.status(loc))
        archive.perform(.viewAsList)
        XCTAssertEqual(archive.model.selection, archive.list.selectedNodes(), "the list shows one selection and the window has another")
    }

    /// Open on the one folder chosen goes into it, and Extract Selected Here takes the file chosen in the columns.
    func testTheSelectedItemsCommandsWorkInTheColumns() throws {
        let archive = try shown()
        try select("sub", in: 0, of: archive)
        archive.perform(.openSelected)
        XCTAssertEqual(archive.model.folder.path, "sub")
        archive.perform(.goBack)
        try select("a.txt", in: 0, of: archive)
        archive.perform(.extractSelectedHere)
        XCTAssertTrue(Hosting.eventually(within: 30) { FileManager.default.fileExists(atPath: self.workspace.path("a.txt")) },
                      "the file chosen in the columns was not extracted")
        XCTAssertFalse(FileManager.default.fileExists(atPath: workspace.path("sub")), "more than the file chosen came out")
    }

    /// A double click on a file opens it, from a temporary copy, in the app the system opens it with; on a folder it goes
    /// into the folder, which the first column then shows.
    func testADoubleClickOpensAFileAndGoesIntoAFolder() throws {
        let archive = try shown()
        try select("a.txt", in: 0, of: archive)
        let screen = UnseenScreen()
        withPrompter(screen) {
            archive.columns.doubleClicked()
            XCTAssertTrue(Hosting.eventually(within: 30) { !screen.reached.isEmpty }, "nothing was opened")
        }
        guard case .open(let url) = try XCTUnwrap(screen.reached.first) else { return XCTFail("\(screen.reached)") }
        addTeardownBlock { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        XCTAssertEqual(url.lastPathComponent, "a.txt")
        try select("sub", in: 0, of: archive)
        archive.columns.doubleClicked()
        XCTAssertEqual(archive.model.folder.path, "sub")
        XCTAssertEqual(names(in: 0, of: archive), try node("sub", in: archive).children.map(\.name))
    }

    /// Going up to the enclosing folder shows it in the first column with the folder left chosen, as the list does.
    func testGoingUpSelectsTheFolderLeftInTheColumns() throws {
        let archive = try shown()
        archive.enter(try node("sub", in: archive))
        archive.perform(.enclosingFolder)
        XCTAssertEqual(archive.model.folder.path, "")
        XCTAssertEqual(archive.model.selection.map(\.path), ["sub"])
        let row = try XCTUnwrap(names(in: 0, of: archive).firstIndex(of: "sub"))
        XCTAssertEqual(archive.columns.browser.selectedRowIndexes(inColumn: 0), [row])
    }

    /// A search shows its matches in the list, as Finder does; once it ends the columns come back, nothing chosen in
    /// them.
    func testASearchShowsTheListAndEndingItBringsBackTheColumns() throws {
        let archive = try shown()
        try select("a.txt", in: 0, of: archive)
        archive.search("b.bin")
        XCTAssertFalse(archive.model.showsColumns)
        XCTAssertTrue(Hosting.eventually { archive.list.view.window === archive.window }, "the matches are not in the list")
        archive.search("")
        XCTAssertTrue(archive.model.showsColumns)
        XCTAssertTrue(Hosting.eventually { archive.columns.browser.window === archive.window }, "the columns did not come back")
        XCTAssertEqual(archive.model.selection, [])
        XCTAssertEqual(archive.columns.selectedNodes(), [], "the columns show a choice the window does not have")
    }

    /// The View menu's two items and the toolbar's choice show the view in use; the list's Expand All and Collapse All
    /// are shut in the columns.
    func testTheViewMenuAndTheToolbarShowTheViewChosen() throws {
        let archive = try shown()
        let host = try XCTUnwrap(archive.host)
        let items = try XCTUnwrap(NSApp.mainMenu?.items).flatMap { $0.submenu?.items ?? [] }
        func item(_ command: Command) throws -> NSMenuItem {
            try XCTUnwrap(items.first { Command(sender: $0) == command }, command.rawValue)
        }
        let list = try item(.viewAsList), columns = try item(.viewAsColumns)
        XCTAssertTrue(host.validateMenuItem(list) && host.validateMenuItem(columns))
        XCTAssertEqual([list.state, columns.state], [.off, .on])
        XCTAssertFalse(host.validateMenuItem(try item(.expandAll)), "Expand All in the columns")
        XCTAssertFalse(host.validateMenuItem(try item(.collapseAll)), "Collapse All in the columns")
        let toolbar = try XCTUnwrap(archive.window?.toolbar)
        let choice = try XCTUnwrap(toolbar.items.compactMap { $0 as? NSToolbarItemGroup }.first { $0.label == loc.t("toolbar_view") })
        toolbar.validateVisibleItems()
        XCTAssertEqual(choice.selectedIndex, 1)
        archive.perform(.viewAsList)
        XCTAssertTrue(host.validateMenuItem(list) && host.validateMenuItem(columns))
        XCTAssertEqual([list.state, columns.state], [.on, .off])
        XCTAssertTrue(host.validateMenuItem(try item(.expandAll)))
        toolbar.validateVisibleItems()
        XCTAssertEqual(choice.selectedIndex, 0)
    }

    /// The view chosen is the one new windows open with, and in later launches; a test run neither reads nor writes it,
    /// whatever the app's own copies have saved in the domain they share with the test host.
    func testTheViewChosenIsRememberedOutsideATestRun() throws {
        XCTAssertNil(ArchiveWindow.viewModeStore, "a test run keeps the view chosen")
        let saved = UserDefaults.standard.object(forKey: ArchiveWindow.viewModeKey) as? String
        let archive = try shown()
        let now = UserDefaults.standard.object(forKey: ArchiveWindow.viewModeKey) as? String
        XCTAssertEqual(now, saved, "a test run wrote the view chosen")
        XCTAssertEqual(ArchiveWindow.make().model.viewMode, .list, "a test run read the view chosen")
        let suiteName = "Phantom-ArchiverTests-ArchiveWindowColumnsTests"
        let suite = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { suite.removePersistentDomain(forName: suiteName) }
        ArchiveWindow.viewModeStore = suite
        archive.perform(.viewAsColumns)
        XCTAssertEqual(suite.string(forKey: ArchiveWindow.viewModeKey), "columns")
        let next = ArchiveWindow.make()
        defer { next.close() }
        XCTAssertEqual(next.model.viewMode, .columns, "a new window did not open with the view chosen")
        archive.perform(.viewAsList)
        XCTAssertEqual(suite.string(forKey: ArchiveWindow.viewModeKey), "list")
        XCTAssertEqual(ArchiveWindow.make().model.viewMode, .list)
    }

    /// A file chosen shows its facts in a column of its own: its kind, size, packed size and date, labelled in the
    /// window's language.
    func testThePreviewColumnTellsAboutTheFile() throws {
        let archive = try shown()
        let file = try node("sub/b.bin", in: archive)
        let browser = archive.columns.browser
        let preview = try XCTUnwrap(archive.columns.browser(browser, previewViewControllerForLeafItem: file) as? ColumnPreview)
        let english = LocalizationManager.preview(.en, defaults: try XCTUnwrap(UserDefaults(suiteName: "Phantom-ArchiverTests-Columns")))
        XCTAssertEqual(preview.facts().first, UTType(filenameExtension: "bin")?.localizedDescription, "the kind is not first")
        XCTAssertTrue(preview.facts().contains(english.t("inspector_size") + ": " + Fmt.size(file.totalSize)), "\(preview.facts())")
        XCTAssertTrue(preview.facts().contains(english.t("inspector_packed_size") + ": " + Fmt.size(file.totalPacked)))
        XCTAssertTrue(preview.facts().contains { $0.hasPrefix(english.t("inspector_modified") + ": ") })
        let turkish = LocalizationManager.preview(.tr, defaults: try XCTUnwrap(UserDefaults(suiteName: "Phantom-ArchiverTests-Columns")))
        archive.columns.applyLanguage(turkish)
        let translated = try XCTUnwrap(archive.columns.browser(browser, previewViewControllerForLeafItem: file) as? ColumnPreview)
        XCTAssertTrue(translated.facts().contains(turkish.t("inspector_size") + ": " + Fmt.size(file.totalSize)), "\(translated.facts())")
        XCTAssertNotEqual(english.t("inspector_size"), turkish.t("inspector_size"))
    }

    /// A long name fits its column as Finder's does, shortened in the middle, and the columns are wide enough to read
    /// one; a file's facts fit the preview column however long its name: nothing stands past the column's edge, the
    /// name wraps across the column's width, the symbol is in sight and a long fact is shortened in the middle.
    func testLongNamesFitTheColumnsAndThePreview() throws {
        let long = String(repeating: "VEHCar_TownDrivingAmbience06_", count: 3) + "CarInterior.wav"
        try Data("x".utf8).write(to: workspace.url("src/sub/\(long)"))
        let archive = try shown()
        let browser = archive.columns.browser
        XCTAssertGreaterThanOrEqual(browser.defaultColumnWidth(), 260, "the columns are too narrow for a name")
        let cell = ColumnCell()
        let row = try XCTUnwrap(names(in: 0, of: archive).firstIndex(of: "a.txt"))
        archive.columns.browser(browser, willDisplayCell: cell, atRow: row, column: 0)
        XCTAssertEqual(cell.lineBreakMode, .byTruncatingMiddle, "a long name loses its end")
        XCTAssertTrue(Hosting.eventually { browser.window === archive.window })
        try select("sub", in: 0, of: archive)
        try select(long, in: 1, of: archive)
        archive.window?.setContentSize(NSSize(width: 1100, height: 600))
        archive.window?.layoutIfNeeded()
        browser.layoutSubtreeIfNeeded()
        func all(_ view: NSView) -> [NSView] { [view] + view.subviews.flatMap(all) }
        let name = try XCTUnwrap(all(browser).compactMap { $0 as? NSTextField }.first { $0.stringValue == long }, "no preview")
        let line = NSFont.boldSystemFont(ofSize: 13).boundingRectForFont.height
        XCTAssertGreaterThan(name.bounds.height, line * 1.5, "the name does not wrap")
        let preview = try XCTUnwrap(name.superview)
        // The name takes the column's width in the pass after the first, as AppKit lays a view out again before drawing
        preview.layoutSubtreeIfNeeded()
        let clip = try XCTUnwrap(sequence(first: preview, next: \.superview).first { $0 is NSClipView }, "the preview is not in a column")
        for view in preview.subviews {
            let frame = view.convert(view.bounds, to: clip)
            XCTAssertTrue(frame.minX >= clip.bounds.minX - 0.5 && frame.maxX <= clip.bounds.maxX + 0.5,
                          "\(type(of: view)) stands past the preview column: \(frame) in \(clip.bounds)")
        }
        XCTAssertGreaterThanOrEqual(name.frame.width, clip.bounds.width - 2 * 12 - 4, "the name does not use the column's width")
        let facts = preview.subviews.compactMap { $0 as? NSTextField }.filter { $0 !== name }
        XCTAssertFalse(facts.isEmpty)
        XCTAssertTrue(facts.allSatisfy { $0.lineBreakMode == .byTruncatingMiddle }, "a long fact would lose its end")
    }

    /// The browser draws its rows in cells that show an icon (a browser left to itself draws them in plain text cells);
    /// each row's is its type's symbol in its family's colour, a
    /// folder's the system's folder icon, and a row chosen shows the symbol plain, for the selection to draw it in the
    /// selection's colour.
    func testTheRowsShowTheirTypesSymbolPlainOnASelection() throws {
        let archive = try shown()
        let browser = archive.columns.browser
        XCTAssertTrue(browser.cellPrototype is ColumnCell, "the rows are not drawn with an icon")
        func image(_ name: String) throws -> NSImage {
            let cell = ColumnCell()
            let row = try XCTUnwrap(names(in: 0, of: archive).firstIndex(of: name), name)
            archive.columns.browser(browser, willDisplayCell: cell, atRow: row, column: 0)
            return try XCTUnwrap(cell.icon, name)
        }
        let text = try image("a.txt")
        XCTAssertFalse(text.isTemplate, "the symbol has no colour")
        XCTAssertTrue(text === TypeIcon.cellImage(for: try node("a.txt", in: archive), selected: false))
        XCTAssertFalse(try image("sub").isTemplate, "a folder got a symbol")
        try select("a.txt", in: 0, of: archive)
        let chosen = try image("a.txt")
        XCTAssertTrue(chosen.isTemplate, "a chosen row kept the colour")
        XCTAssertTrue(chosen === TypeIcon.image(TypeIcon.kind(named: "a.txt")))
    }

    /// Quick Look finds the columns' controller in the responder chain from the browser and is let take control there,
    /// and the file chosen in the columns is what it gets ready to show; the panel itself is never made in a test run.
    func testQuickLookFindsTheColumnsInTheResponderChain() throws {
        let archive = try shown()
        XCTAssertTrue(Hosting.eventually { archive.columns.browser.window === archive.window })
        var chain: [NSResponder] = []
        var responder: NSResponder? = archive.columns.browser
        while let current = responder {
            chain.append(current)
            responder = current.nextResponder
        }
        XCTAssertTrue(chain.contains { $0 === archive.columns }, "\(chain.map { type(of: $0) })")
        XCTAssertTrue(archive.columns.acceptsPreviewPanelControl(nil))
        try select("a.txt", in: 0, of: archive)
        var ready = false
        archive.list.prepareQuickLook { ready = true }
        XCTAssertTrue(Hosting.eventually(within: 30) { ready }, "nothing was made ready to show")
        let shown = try XCTUnwrap(archive.list.previewURLs.first)
        addTeardownBlock { try? FileManager.default.removeItem(at: shown.deletingLastPathComponent()) }
        XCTAssertEqual(archive.list.previewURLs.map(\.lastPathComponent), ["a.txt"])
    }
}
