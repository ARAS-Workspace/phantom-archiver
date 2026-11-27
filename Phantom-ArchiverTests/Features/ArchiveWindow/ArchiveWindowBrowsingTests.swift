import XCTest
@testable import PhantomArchiver

/// What an archive window shows as the user browses it: the tree sorted by any column, folders first in name order, in
/// either direction and all the way down; the selection and the folders opened, kept through a new order, a new
/// listing, a search and a way back; the columns (in ArchiveWindowBrowsingTests+Columns): the header's menu, the name
/// column first and a divider's fit; ⌘→ and ⌘← (in ArchiveWindowBrowsingTests+Keys); the filter's flat list of matching
/// paths; a folder entered opening at its top (in ArchiveWindowBrowsingTests+Folders); and the status line for no
/// archive, an archive, a filter and a selection, with the archive's flags in the app's language. The windows are
/// never shown, and the test run keeps AppKit from saving their frames, columns and sort order
/// (PHANTOM_ARCHIVER_DEBUG_UNSEEN); each test puts back the language it found.
@MainActor
final class ArchiveWindowBrowsingTests: XCTestCase {
    var workspace: Workspace!
    private var language: LocalizationManager.Language!
    private var savedLanguage: Any?

    override func setUpWithError() throws {
        workspace = try Workspace()
        language = loc.current
        savedLanguage = Prefs.defaults.object(forKey: LocalizationManager.defaultsKey)
        setDebugAnswers()
    }

    override func tearDown() {
        clearDebugAnswers()
        loc.current = language
        Prefs.defaults.set(savedLanguage, forKey: LocalizationManager.defaultsKey)
        workspace = nil
    }

    // MARK: Archives

    /// Bytes 7-Zip cannot shrink, the same on every run.
    private func noise(_ count: Int) -> Data {
        var state: UInt32 = 2_463_534_242
        return Data((0..<count).map { _ in
            state ^= state << 13; state ^= state >> 17; state ^= state << 5
            return UInt8(truncatingIfNeeded: state)
        })
    }

    /// Writes `data` at `relative` in the workspace, modified at `year`-06-01.
    func write(_ data: Data, _ relative: String, year: Int) throws {
        let url = workspace.url(relative)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: url)
        try setYear(year, of: relative)
    }

    private func setYear(_ year: Int, of relative: String) throws {
        let date = try XCTUnwrap(DateComponents(calendar: Calendar(identifier: .gregorian), year: year, month: 6, day: 1).date)
        try FileManager.default.setAttributes([.modificationDate: date], ofItemAtPath: workspace.path(relative))
    }

    /// A ZIP whose top-level items each sort elsewhere by name, size, packed size, ratio and date: two folders, one
    /// with two files inside, and four files, two of them named "file2" and "file10".
    func browsingArchive() throws -> String {
        try write(Data(count: 3000), "tree/b-folder/inner-a.txt", year: 2015)
        try write(noise(50), "tree/b-folder/inner-b.bin", year: 2016)
        try write(noise(100), "tree/a-folder/deep/z.bin", year: 2017)
        try write(noise(5000), "tree/Big.bin", year: 2020)
        try write(Data(count: 10), "tree/small.txt", year: 2021)
        try write(Data(count: 200), "tree/file2.txt", year: 2022)
        try write(Data(count: 100), "tree/file10.txt", year: 2023)
        for (folder, year) in [("tree/a-folder/deep", 2018), ("tree/a-folder", 2019), ("tree/b-folder", 2024)] {
            try setYear(year, of: folder)
        }
        let archive = workspace.path("browse.zip")
        let items = ["a-folder", "b-folder", "Big.bin", "small.txt", "file2.txt", "file10.txt"].map { workspace.path("tree/\($0)") }
        create(archive, items, SevenZipBridge.CreateOptions(format: "zip"))
        return archive
    }

    func opened(_ archive: String) throws -> ArchiveWindow {
        let controller = ArchiveWindow.make()
        controller.open(archive)
        XCTAssertNotNil(controller.model.info, archive)
        return controller
    }

    // MARK: Reading the window

    /// The rows the outline shows, every folder expanded: paths while a filter is on, otherwise paths too.
    private func rows(_ controller: ArchiveWindow) -> [String] {
        let outline = controller.list.outline
        outline.expandItem(nil, expandChildren: true)
        return (0..<outline.numberOfRows).compactMap { (outline.item(atRow: $0) as? Node)?.path.precomposedStringWithCanonicalMapping }
    }

    /// The name column's text in `row`.
    private func shownName(_ controller: ArchiveWindow, row: Int) -> String? {
        let cell = controller.list.outline.view(atColumn: 0, row: row, makeIfNecessary: true) as? NSTableCellView
        return cell?.textField?.stringValue
    }

    private func topLevel(_ controller: ArchiveWindow) -> [String] {
        let outline = controller.list.outline
        return (0..<outline.numberOfChildren(ofItem: nil)).compactMap { (outline.child($0, ofItem: nil) as? Node)?.path }
    }

    private func sort(_ controller: ArchiveWindow, by key: String, ascending: Bool = true) {
        controller.list.outline.sortDescriptors = [NSSortDescriptor(key: key, ascending: ascending)]
    }

    private func filter(_ controller: ArchiveWindow, _ text: String) {
        controller.search(text)
    }

    private func select(_ paths: [String], in controller: ArchiveWindow) throws {
        let outline = controller.list.outline
        outline.expandItem(nil, expandChildren: true)
        let rows = try paths.map { path in
            try XCTUnwrap((0..<outline.numberOfRows).first { (outline.item(atRow: $0) as? Node)?.path == path }, path)
        }
        outline.selectRowIndexes(IndexSet(rows), byExtendingSelection: false)
    }

    /// Selects the rows showing `paths`, opening no folder.
    func pick(_ paths: [String], in controller: ArchiveWindow) throws {
        let outline = controller.list.outline
        let rows = try paths.map { path in
            try XCTUnwrap((0..<outline.numberOfRows).first { (outline.item(atRow: $0) as? Node)?.path == path }, path)
        }
        outline.selectRowIndexes(IndexSet(rows), byExtendingSelection: false)
    }

    /// The folders open in the list, by path.
    func openFolders(_ controller: ArchiveWindow) -> [String] {
        let outline = controller.list.outline
        return (0..<outline.numberOfRows).compactMap { outline.item(atRow: $0) as? Node }.filter { outline.isItemExpanded($0) }.map(\.path)
    }

    private func open(_ path: String, in controller: ArchiveWindow) throws {
        controller.list.outline.expandItem(try XCTUnwrap(controller.model.node(at: path), path))
    }

    /// The name column shows a folder's system icon and a file's family symbol in its colour, white like the text on a
    /// row selected in the key window, and in its colour again once the row is not.
    func testTheListShowsEachTypesSymbolWhiteOnASelection() throws {
        let controller = try opened(try browsingArchive())
        defer { controller.close() }
        let outline = controller.list.outline
        func cell(_ path: String) throws -> NameCell {
            let row = try XCTUnwrap((0..<outline.numberOfRows).first { (outline.item(atRow: $0) as? Node)?.path == path }, path)
            return try XCTUnwrap(outline.view(atColumn: 0, row: row, makeIfNecessary: true) as? NameCell, path)
        }
        let folder = try cell("a-folder")
        XCTAssertFalse(try XCTUnwrap(folder.imageView?.image).isTemplate, "a folder got a symbol")
        XCTAssertNil(folder.imageView?.contentTintColor)
        let text = try cell("small.txt")
        XCTAssertTrue(text.imageView?.image === TypeIcon.icon(named: "small.txt").image)
        XCTAssertEqual(text.imageView?.contentTintColor, TypeIcon.kind(named: "small.txt").color)
        let archive = try cell("Big.bin")
        XCTAssertEqual(archive.imageView?.contentTintColor, TypeIcon.kind(named: "Big.bin").color)
        text.backgroundStyle = .emphasized
        XCTAssertNil(text.imageView?.contentTintColor, "the symbol kept its colour on a selection")
        text.backgroundStyle = .normal
        XCTAssertEqual(text.imageView?.contentTintColor, TypeIcon.kind(named: "small.txt").color)
    }

    /// Open goes into the one folder selected and the list shows what it holds; the enclosing folder, back and forward
    /// return with the folder left selected.
    func testOpenGoesIntoAFolderAndBackComesOut() throws {
        let controller = try opened(try browsingArchive())
        defer { controller.close() }
        let outline = controller.list.outline
        outline.selectRowIndexes([outline.row(forItem: try XCTUnwrap(controller.model.node(at: "a-folder")))], byExtendingSelection: false)
        controller.perform(.openSelected)
        XCTAssertEqual(topLevel(controller), ["a-folder/deep"])
        let deep = try XCTUnwrap(controller.list.outline.child(0, ofItem: nil))
        XCTAssertTrue(controller.list.outline.isItemExpanded(deep), "the one folder in the folder is not opened")
        controller.perform(.enclosingFolder)
        XCTAssertEqual(Array(topLevel(controller).prefix(2)), ["a-folder", "b-folder"])
        XCTAssertEqual(controller.model.selection.map(\.path), ["a-folder"], "the folder left is not selected")
        controller.perform(.goBack)
        XCTAssertEqual(topLevel(controller), ["a-folder/deep"])
        controller.perform(.goForward)
        XCTAssertEqual(controller.model.selection.map(\.path), ["a-folder"])
    }

    /// A double click goes into a folder, as Finder's does; it does not open it in place.
    func testADoubleClickGoesIntoAFolder() throws {
        let controller = try opened(try browsingArchive())
        defer { controller.close() }
        let outline = controller.list.outline
        let row = try XCTUnwrap((0..<outline.numberOfRows).first { (outline.item(atRow: $0) as? Node)?.path == "b-folder" })
        controller.list.open(row: row)
        XCTAssertEqual(topLevel(controller), ["b-folder/inner-a.txt", "b-folder/inner-b.bin"])
        controller.list.open(row: -1)
        XCTAssertEqual(controller.model.folder.path, "b-folder")
    }

    /// Going into a folder found by a search ends the search, the toolbar's field emptied: the list shows the folder, not
    /// the matches.
    func testASearchEndsWhenAFolderIsEntered() throws {
        let controller = try opened(try browsingArchive())
        defer { controller.close() }
        let field = try XCTUnwrap(controller.window?.toolbar?.items.compactMap { $0 as? NSSearchToolbarItem }.first).searchField
        field.stringValue = "b-folder"
        XCTAssertTrue(field.sendAction(field.action, to: field.target))
        XCTAssertNotNil(controller.model.filtered)
        try select(["b-folder"], in: controller)
        controller.perform(.openSelected)
        XCTAssertEqual(controller.model.filterText, "")
        XCTAssertNil(controller.model.filtered)
        XCTAssertEqual(field.stringValue, "", "the search field kept the search")
        XCTAssertEqual(topLevel(controller), ["b-folder/inner-a.txt", "b-folder/inner-b.bin"])
    }

    /// The status line under the list, in the window's language; ArchiveWindowViewTests reads it off the window.
    private func status(_ controller: ArchiveWindow) throws -> String {
        controller.model.status(controller.localization)
    }

    private func text(_ key: String) throws -> String {
        let url = try XCTUnwrap(Bundle.main.url(forResource: loc.current.rawValue, withExtension: "json", subdirectory: "translations"))
        return try XCTUnwrap(JSONDecoder().decode([String: String].self, from: Data(contentsOf: url))[key], key)
    }

    // MARK: Sorting

    /// Folders first in name order, either way, and among the files by any other column, as Finder's with "Keep folders
    /// on top" for its name order; a name sorts as people count ("file2" before "file10"), and equal values keep the
    /// names' order.
    func testTheTreeSortsByEachColumnFoldersFirstInNameOrder() throws {
        let controller = try opened(try browsingArchive())
        defer { controller.close() }
        let byName = ["a-folder", "b-folder", "Big.bin", "file2.txt", "file10.txt", "small.txt"]
        XCTAssertEqual(topLevel(controller), byName)
        sort(controller, by: "name", ascending: false)
        XCTAssertEqual(topLevel(controller), ["b-folder", "a-folder", "small.txt", "file10.txt", "file2.txt", "Big.bin"])
        sort(controller, by: "size")
        XCTAssertEqual(topLevel(controller), ["small.txt", "a-folder", "file10.txt", "file2.txt", "b-folder", "Big.bin"])
        sort(controller, by: "size", ascending: false)
        XCTAssertEqual(topLevel(controller), ["Big.bin", "b-folder", "file2.txt", "a-folder", "file10.txt", "small.txt"])
        sort(controller, by: "date")
        XCTAssertEqual(topLevel(controller), ["a-folder", "Big.bin", "small.txt", "file2.txt", "file10.txt", "b-folder"])

        let nodes = controller.model.root.children
        for (key, value) in [("packed", { (node: Node) in Double(node.totalPacked) }),
                             ("ratio", { (node: Node) in node.totalSize > 0 ? Double(node.totalPacked) / Double(node.totalSize) : 0 })] {
            for ascending in [true, false] {
                sort(controller, by: key, ascending: ascending)
                let shown = topLevel(controller).compactMap { path in nodes.first { $0.path == path } }
                XCTAssertEqual(shown.count, 6)
                for (left, right) in zip(shown, shown.dropFirst()) {
                    let inOrder = ascending ? value(left) <= value(right) : value(left) >= value(right)
                    let tied = value(left) == value(right)
                    XCTAssertTrue(inOrder && (!tied || left.name.localizedStandardCompare(right.name) == .orderedAscending),
                                  "\(key) \(ascending ? "up" : "down"): \(left.name) before \(right.name)")
                }
            }
        }
    }

    /// Items of equal value come in their names' order whatever came before: two files of one size, the later named
    /// first by date, sort by name once their size is the key.
    func testEqualValuesComeInTheirNamesOrder() throws {
        try write(Data(count: 64), "ties/tie-a.txt", year: 2023)
        try write(Data(count: 64), "ties/tie-b.txt", year: 2021)
        let archive = workspace.path("ties.zip")
        create(archive, ["tie-a.txt", "tie-b.txt"].map { workspace.path("ties/\($0)") }, SevenZipBridge.CreateOptions(format: "zip"))
        let controller = try opened(archive)
        defer { controller.close() }
        sort(controller, by: "date")
        XCTAssertEqual(topLevel(controller), ["tie-b.txt", "tie-a.txt"])
        for ascending in [true, false] {
            sort(controller, by: "size", ascending: ascending)
            XCTAssertEqual(topLevel(controller), ["tie-a.txt", "tie-b.txt"], ascending ? "up" : "down")
            sort(controller, by: "date")
        }
    }

    /// A new sort reaches into every folder, and a filter on at the time follows it.
    func testANewSortReachesEveryFolderAndTheFilter() throws {
        let controller = try opened(try browsingArchive())
        defer { controller.close() }
        XCTAssertEqual(rows(controller).filter { $0.hasPrefix("b-folder/") }, ["b-folder/inner-a.txt", "b-folder/inner-b.bin"])
        sort(controller, by: "size")
        XCTAssertEqual(rows(controller).filter { $0.hasPrefix("b-folder/") }, ["b-folder/inner-b.bin", "b-folder/inner-a.txt"])
        filter(controller, "file")
        XCTAssertEqual(rows(controller), ["file10.txt", "file2.txt"])
        sort(controller, by: "size", ascending: false)
        XCTAssertEqual(rows(controller), ["file2.txt", "file10.txt"])
    }

    /// The order the list shows is the model's from the start: AppKit puts back the order saved under the list's
    /// autosave name before the list has a data source to tell (measured outside the test run, which saves nothing),
    /// so the list hands the model the order it was given.
    func testTheListHandsTheModelTheOrderItWasGiven() throws {
        let controller = ArchiveWindow.make()
        defer { controller.close() }
        let outline = controller.list.outline
        let source = outline.dataSource
        outline.dataSource = nil
        outline.sortDescriptors = [NSSortDescriptor(key: "size", ascending: false)]
        outline.dataSource = source
        controller.list.followSortOrder()
        controller.open(try browsingArchive())
        XCTAssertEqual(topLevel(controller), ["Big.bin", "b-folder", "file2.txt", "a-folder", "file10.txt", "small.txt"],
                       "the list shows one order and the model sorts by another")
    }

    /// A new order keeps the items selected, as Finder's, in the tree and among a search's matches.
    func testANewOrderKeepsTheSelection() throws {
        let controller = try opened(try browsingArchive())
        defer { controller.close() }
        try open("b-folder", in: controller)
        try pick(["small.txt", "b-folder/inner-b.bin"], in: controller)
        sort(controller, by: "size", ascending: false)
        XCTAssertEqual(Set(controller.model.selection.map(\.path)), ["small.txt", "b-folder/inner-b.bin"],
                       "the selection did not follow its items")
        filter(controller, "file")
        try pick(["file2.txt"], in: controller)
        sort(controller, by: "size")
        XCTAssertEqual(controller.model.selection.map(\.path), ["file2.txt"], "a match lost its selection")
    }

    /// Listing the archive again keeps the folders opened and the items selected that are still in it.
    func testRefreshKeepsTheSelectionAndTheOpenFolders() throws {
        let controller = try opened(try browsingArchive())
        defer { controller.close() }
        try open("b-folder", in: controller)
        try pick(["b-folder/inner-a.txt", "Big.bin"], in: controller)
        controller.perform(.refresh)
        XCTAssertEqual(openFolders(controller), ["b-folder"])
        XCTAssertEqual(Set(controller.model.selection.map(\.path)), ["b-folder/inner-a.txt", "Big.bin"])
    }

    /// A search narrowing keeps the match selected; the search over, the list is as it was before it began, its folders
    /// open and its selection back, as Finder's window is when it leaves a search.
    func testASearchEndsWhereItBegan() throws {
        let controller = try opened(try browsingArchive())
        defer { controller.close() }
        try open("b-folder", in: controller)
        try pick(["small.txt"], in: controller)
        filter(controller, "file")
        try pick(["file2.txt"], in: controller)
        filter(controller, "file2")
        XCTAssertEqual(controller.model.selection.map(\.path), ["file2.txt"], "a match lost its selection as the search narrowed")
        filter(controller, "")
        XCTAssertEqual(openFolders(controller), ["b-folder"])
        XCTAssertEqual(controller.model.selection.map(\.path), ["small.txt"], "the search did not end where it began")
    }

    /// The folders opened stay open when the window comes back from a folder it went into; Expand All and Collapse All
    /// are remembered as opening and closing each folder are.
    func testOpenFoldersStayOpenWhenTheWindowComesBack() throws {
        let controller = try opened(try browsingArchive())
        defer { controller.close() }
        try open("b-folder", in: controller)
        controller.enter(try XCTUnwrap(controller.model.node(at: "a-folder")))
        controller.perform(.goBack)
        XCTAssertEqual(openFolders(controller), ["b-folder"])
        controller.perform(.expandAll)
        controller.perform(.refresh)
        XCTAssertEqual(openFolders(controller), ["a-folder", "a-folder/deep", "b-folder"])
        controller.perform(.collapseAll)
        controller.perform(.refresh)
        XCTAssertEqual(openFolders(controller), [])
    }

    // MARK: Filtering

    /// The filter matches anywhere in an item's path, whatever the case, after the spaces around it are trimmed; it
    /// shows a flat list of paths that do not expand, and clearing it brings the tree back.
    func testTheFilterListsMatchingPaths() throws {
        let controller = try opened(try browsingArchive())
        defer { controller.close() }
        filter(controller, "  FILE ")
        XCTAssertEqual(rows(controller), ["file2.txt", "file10.txt"])
        filter(controller, "b-folder/inner")
        XCTAssertEqual(rows(controller), ["b-folder/inner-a.txt", "b-folder/inner-b.bin"])
        XCTAssertEqual(shownName(controller, row: 0), "b-folder/inner-a.txt", "the filter shows the path an item has in the archive")
        filter(controller, "deep")
        XCTAssertEqual(rows(controller), ["a-folder/deep", "a-folder/deep/z.bin"])
        // Sorted as one list by name, not in the tree's order, which would put a-folder's first
        filter(controller, ".bin")
        XCTAssertEqual(rows(controller), ["Big.bin", "b-folder/inner-b.bin", "a-folder/deep/z.bin"])
        filter(controller, "deep")
        let outline = controller.list.outline
        XCTAssertFalse(outline.isExpandable(try XCTUnwrap(outline.item(atRow: 0))), "a folder in the list opens")
        filter(controller, "")
        XCTAssertEqual(topLevel(controller), ["a-folder", "b-folder", "Big.bin", "file2.txt", "file10.txt", "small.txt"])
        XCTAssertEqual(shownName(controller, row: 0), "a-folder", "the tree shows names")
        XCTAssertNil(controller.model.filtered)
    }

    /// A name is found whether the letters typed pair as in English or as in Turkish, in any language and region:
    /// "istanbul" finds "İstanbul", "I" finds "ılık" as well as "IRMAK", and "ILIK" and "ırmak" find their Turkish
    /// pairs. The filter followed the region's rules alone, and in en_TR found none of these.
    func testTheFilterKnowsTurkishCasePairs() throws {
        let names = ["\u{130}stanbul.txt", "\u{131}l\u{131}k.txt", "IRMAK.txt", "istanbul2.txt"]
        for name in names { try workspace.writeComposed(Data("t".utf8), to: name) }
        let archive = workspace.path("turkish.7z")
        create(archive, names.map { workspace.path($0) }, SevenZipBridge.CreateOptions(format: "7z"))
        let controller = try opened(archive)
        defer { controller.close() }
        func found(_ text: String) -> Set<String> {
            filter(controller, text)
            return Set(rows(controller))
        }
        XCTAssertEqual(found("istanbul"), ["\u{130}stanbul.txt", "istanbul2.txt"])
        XCTAssertEqual(found("I"), ["\u{131}l\u{131}k.txt", "IRMAK.txt", "istanbul2.txt"])
        XCTAssertEqual(found("ILIK"), ["\u{131}l\u{131}k.txt"])
        XCTAssertEqual(found("\u{131}rmak"), ["IRMAK.txt"])
        XCTAssertEqual(found("irmak"), ["IRMAK.txt"])
    }

    // MARK: Status

    /// No archive, an archive's totals, a filter's matches, and a selection, which comes before the filter.
    func testTheStatusLineFollowsTheArchiveTheFilterAndTheSelection() throws {
        let empty = ArchiveWindow.make()
        defer { empty.close() }
        XCTAssertEqual(try status(empty), try text("status_no_archive"))

        let controller = try opened(try browsingArchive())
        defer { controller.close() }
        let info = try XCTUnwrap(controller.model.info)
        XCTAssertEqual(info.fileCount, 7)
        let summary = String(format: try text("status_summary"), 7, Fmt.size(info.totalSize), Fmt.size(info.totalPacked))
        XCTAssertEqual(try status(controller), summary + "   •   ZIP")
        filter(controller, "file")
        XCTAssertEqual(try status(controller), String(format: try text("status_matches"), 2) + "   •   ZIP")
        try select(["file2.txt"], in: controller)
        XCTAssertEqual(try status(controller), String(format: try text("status_selection"), 1, Fmt.size(200)) + "   •   ZIP")
        filter(controller, "")
        try select(["Big.bin", "small.txt"], in: controller)
        XCTAssertEqual(try status(controller), String(format: try text("status_selection"), 2, Fmt.size(5010)) + "   •   ZIP")
    }

    /// A folder selected with a file inside it counts the file once, so the selection is as large as the folder; a
    /// file beside it whose name starts like the folder's is not inside it. It counted the file twice: 2 KB for a
    /// 1000-byte file and its folder.
    func testASelectionCountsEachItemsSizeOnce() throws {
        try write(noise(1000), "once/d/f.bin", year: 2020)
        try write(noise(500), "once/d-notes.txt", year: 2020)
        let archive = workspace.path("once.zip")
        create(archive, ["d", "d-notes.txt"].map { workspace.path("once/\($0)") }, SevenZipBridge.CreateOptions(format: "zip"))
        let controller = try opened(archive)
        defer { controller.close() }
        try select(["d", "d/f.bin"], in: controller)
        XCTAssertEqual(try status(controller), String(format: try text("status_selection"), 2, Fmt.size(1000)) + "   •   ZIP")
        try select(["d", "d/f.bin", "d-notes.txt"], in: controller)
        XCTAssertEqual(try status(controller), String(format: try text("status_selection"), 3, Fmt.size(1500)) + "   •   ZIP")
    }

    /// The archive's flags in the status line, in both languages: solid, encrypted headers, encrypted files and the
    /// number of volumes.
    func testTheStatusLineNamesTheArchivesFlagsInTheAppsLanguage() throws {
        // Two files, as 7-Zip makes a single file's archive no solid block
        try write(noise(3000), "flags/data.bin", year: 2020)
        try write(Data(count: 3000), "flags/zeros.txt", year: 2020)
        let source = [workspace.path("flags/data.bin"), workspace.path("flags/zeros.txt")]
        let headers = workspace.path("headers.7z"), files = workspace.path("files.zip"), volumes = workspace.path("volumes.7z")
        create(headers, source, SevenZipBridge.CreateOptions(format: "7z", password: "pw", encryptHeaders: true))
        create(files, source, SevenZipBridge.CreateOptions(format: "zip", password: "pw"))
        create(volumes, source, SevenZipBridge.CreateOptions(format: "7z", volumeSize: 1024))
        let parts = try FileManager.default.contentsOfDirectory(atPath: workspace.root.path).filter { $0.hasPrefix("volumes.7z.") }
        XCTAssertGreaterThan(parts.count, 1)
        let english = [
            headers: "7z, solid, encrypted headers", files: "ZIP, encrypted files", volumes + ".001": "7z, solid, \(parts.count) volumes",
        ]
        for language in [LocalizationManager.Language.en, .tr] {
            loc.current = language
            let solid = try text("status_flag_solid")
            let expected = [
                headers: "7z, \(solid), \(try text("status_flag_encrypted_headers"))",
                files: "ZIP, \(try text("status_flag_encrypted_files"))",
                volumes + ".001": "7z, \(solid), " + String(format: try text("status_flag_volumes"), parts.count),
            ]
            for (archive, flags) in expected {
                var controller: ArchiveWindow?
                try withEnvironment([.password: "pw"]) { controller = try opened(archive) }
                defer { controller?.close() }
                let shown = try status(try XCTUnwrap(controller))
                XCTAssertTrue(shown.hasSuffix("   •   " + flags), "\(language): \(shown)")
                if language == .en { XCTAssertTrue(shown.hasSuffix("   •   " + (english[archive] ?? "")), shown) }
            }
        }
    }

    // MARK: The tree

    /// A file and a folder of one name are both shown, with the folder's items, whichever comes first in the archive.
    /// A ZIP holding "x" and then "x/y" showed one row, "x", which did not open: the file took in the folder's items.
    func testAFileAndAFolderOfOneNameAreBothShown() {
        func shown(_ entries: [ArchiveEntry]) -> [String] {
            var paths: [String] = []
            func walk(_ node: Node) {
                for child in node.children {
                    paths.append(child.path + (child.isDir ? "/" : ""))
                    if child.isDir { walk(child) }
                }
            }
            walk(Node.buildTree(entries))
            return paths
        }
        let file = ArchiveEntry(name: "x", isDirectory: false, size: 1), inside = ArchiveEntry(name: "x/y", isDirectory: false, size: 1)
        XCTAssertEqual(shown([inside, file]), ["x/", "x/y", "x"])
        XCTAssertEqual(shown([file, inside]), ["x/", "x/y", "x"])
    }
}
