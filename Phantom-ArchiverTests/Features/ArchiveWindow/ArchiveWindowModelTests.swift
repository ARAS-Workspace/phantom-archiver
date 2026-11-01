import XCTest
@testable import PhantomArchiver

/// An archive window without its window, on real archives listed without a question: opening and listing again, the
/// filter and the order, the title, the status line and which commands it allows.
@MainActor
final class ArchiveWindowModelTests: XCTestCase {
    private var workspace: Workspace!
    private var listings = 0

    override func setUpWithError() throws {
        workspace = try Workspace()
        listings = 0
    }

    override func tearDown() {
        workspace = nil
    }

    /// A model listing archives as ArchiveReader does, without asking for a password; a missing archive lists nothing.
    private func model() -> ArchiveWindowModel {
        ArchiveWindowModel { [unowned self] path, password in
            listings += 1
            guard case .ok(let info) = ArchiveReader.list(path, password: password) else { return nil }
            return info
        }
    }

    private func archive(_ name: String, _ format: String, solid: Int32 = -1) -> String {
        let path = workspace.path(name)
        create(path, workspace.sources, SevenZipBridge.CreateOptions(format: format, solid: solid))
        return path
    }

    private func opened(_ path: String) -> ArchiveWindowModel {
        let model = model()
        model.open(path)
        XCTAssertTrue(model.reload())
        return model
    }

    private func names(_ nodes: [Node]) -> [String] { nodes.map(\.name) }

    func testOpeningListsTheArchive() {
        let path = archive("kept.zip", "zip")
        let model = model()
        model.password = "earlier"
        model.open(path)
        XCTAssertNil(model.password, "the last archive's password was kept")
        XCTAssertTrue(model.reload())
        XCTAssertEqual(model.archivePath, path)
        XCTAssertEqual(model.info?.fileCount, 3)
        XCTAssertEqual(names(model.root.children), ["sub", "a.txt"], "folders first, then by name")
        XCTAssertEqual(model.title, "kept.zip")
        XCTAssertEqual(model.subtitle, workspace.root.lastPathComponent, "the subtitle is the folder's name alone")
        XCTAssertEqual(model.location, AppInfo.abbreviate(workspace.root.path))
    }

    /// The password counts as accepted once the archive, its names locked, has listed with it, or once an operation has
    /// gone through with it; another password (a decomposed form is another), a new archive or closing it make it one to
    /// check again, and an operation that hands back no password leaves it as it was.
    func testThePasswordCountsAsAcceptedOnceItHasWorked() {
        var options = SevenZipBridge.CreateOptions(format: "7z", password: "pw")
        options.encryptHeaders = true
        let locked = workspace.path("locked.7z")
        create(locked, workspace.sources, options)
        let model = ArchiveWindowModel { path, password in
            password = password ?? "pw"
            guard case .ok(let info) = ArchiveReader.list(path, password: password) else { return nil }
            return info
        }
        model.open(locked)
        XCTAssertTrue(model.reload())
        XCTAssertTrue(model.passwordAccepted, "the names listed with it")

        model.open(archive("plain.zip", "zip"))
        XCTAssertTrue(model.reload())
        XCTAssertFalse(model.passwordAccepted, "a new archive")
        model.keep("typed", accepted: false)
        XCTAssertEqual(model.password, "typed")
        XCTAssertFalse(model.passwordAccepted)
        model.keep("typed", accepted: true)
        XCTAssertTrue(model.passwordAccepted, "an operation went through with it")
        model.keep("typed", accepted: false)
        XCTAssertTrue(model.passwordAccepted, "a later operation that did not go through")
        model.keep(nil, accepted: false)
        XCTAssertEqual(model.password, "typed")
        XCTAssertTrue(model.passwordAccepted, "no password handed back")
        model.keep("şifre", accepted: true)
        model.keep("şifre".decomposedStringWithCanonicalMapping, accepted: false)
        XCTAssertTrue(model.password?.unicodeScalars.elementsEqual("şifre".decomposedStringWithCanonicalMapping.unicodeScalars) == true)
        XCTAssertFalse(model.passwordAccepted, "a decomposed form is another password")
        model.keep("closing", accepted: true)
        model.close()
        XCTAssertNil(model.password)
        XCTAssertFalse(model.passwordAccepted, "the archive closed")

        model.open(locked)
        XCTAssertTrue(model.reload())
        model.open(workspace.path("missing.7z"))
        XCTAssertFalse(model.reload())
        XCTAssertFalse(model.passwordAccepted, "an archive that did not open")
    }

    /// Folders whose names read alike stay apart: "/dir" (a tar keeps the slash) beside "dir", and a name composed
    /// beside the same name decomposed; each folder entered is the one shown. "/dir" and "dir" led to whichever came
    /// first, and the two spellings were one folder.
    func testFoldersWhoseNamesReadAlikeStayApart() throws {
        let names = ["/dir/b.txt", "dir/c.txt", "caf\u{E9}/n.txt", "cafe\u{301}/d.txt"]
        let model = ArchiveWindowModel { path, _ in
            ArchiveInfo(path: path, kind: .other, details: "", entries: names.map { ArchiveEntry(name: $0, isDirectory: false) })
        }
        model.open("/x.tar")
        XCTAssertTrue(model.reload())
        for path in ["/dir", "dir", "caf\u{E9}", "cafe\u{301}"] {
            let folder = try XCTUnwrap(model.root.children.first { $0.path.unicodeScalars.elementsEqual(path.unicodeScalars) },
                                       "no folder \(path.unicodeScalars.map { String($0.value, radix: 16) })")
            model.enter(folder)
            XCTAssertTrue(model.folder === folder, path)
            XCTAssertEqual(model.folder.children.count, 1, path)
        }
        model.close()
        XCTAssertTrue(model.folder === model.root, "the closed archive's folder is still shown")
    }

    /// Into a folder, back, forward and up: the folder the window shows and its history, which a file, the folder
    /// itself and the top's enclosing folder leave as they were. Listing again keeps the folder; opening an archive, or
    /// closing it, starts again at the top with no history.
    func testGoingIntoFoldersAndBack() throws {
        let path = archive("folders.zip", "zip")
        let model = opened(path)
        XCTAssertEqual(model.folder.path, "")
        XCTAssertEqual(model.node(at: "sub")?.path, "sub")
        XCTAssertNil(model.node(at: "sub/nothing"))
        XCTAssertNil(model.node(at: "a.txt"), "a file was taken for a folder")
        XCTAssertEqual([model.canPerform(.goBack), model.canPerform(.goForward), model.canPerform(.enclosingFolder)], [false, false, false])
        let sub = try XCTUnwrap(model.node(at: "sub"))
        model.enter(sub)
        XCTAssertEqual(model.folder.path, "sub")
        XCTAssertEqual(model.folder.children.count, 2)
        XCTAssertEqual([model.canPerform(.goBack), model.canPerform(.goForward), model.canPerform(.enclosingFolder)], [true, false, true])
        model.enter(try XCTUnwrap(model.folder.children.first { !$0.isDir }))
        model.enter(model.folder)
        XCTAssertEqual(model.back, [""], "a file or the folder itself went into the history")
        model.goBack()
        XCTAssertEqual(model.folder.path, "")
        XCTAssertEqual(model.forward, ["sub"])
        XCTAssertTrue(model.canPerform(.goForward))
        model.goForward()
        XCTAssertEqual(model.folder.path, "sub")
        XCTAssertEqual(model.forward, [])
        model.goUp()
        XCTAssertEqual(model.folder.path, "")
        XCTAssertEqual(model.back, ["", "sub"])
        model.goUp()
        XCTAssertEqual(model.back, ["", "sub"], "the top has an enclosing folder")
        model.goBack()
        XCTAssertEqual(model.forward, [""])
        model.goUp()
        XCTAssertEqual(model.forward, [], "going into a folder kept the way forward")
        model.enter(sub)
        XCTAssertTrue(model.reload())
        XCTAssertEqual(model.folder.path, "sub", "listing again left the folder")
        model.open(path)
        XCTAssertTrue(model.reload())
        XCTAssertEqual([model.folder.path] + model.back + model.forward, [""])
        model.enter(try XCTUnwrap(model.node(at: "sub")))
        model.close()
        XCTAssertEqual([model.folderPath] + model.back + model.forward, [""])
    }

    /// The path runs from the archive's top to the folder shown, or to the one item selected wherever it is, a search's
    /// result included; with several selected it ends at the folder.
    func testThePathFollowsTheFolderAndTheSelection() throws {
        let model = opened(archive("path.zip", "zip"))
        XCTAssertEqual(model.pathNodes.map(\.path), [""])
        let sub = try XCTUnwrap(model.node(at: "sub"))
        model.enter(sub)
        XCTAssertEqual(model.pathNodes.map(\.path), ["", "sub"])
        model.selection = [try XCTUnwrap(sub.children.first { $0.name == "b.bin" })]
        XCTAssertEqual(model.pathNodes.map(\.path), ["", "sub", "sub/b.bin"])
        model.selection = sub.children
        XCTAssertEqual(model.pathNodes.map(\.path), ["", "sub"])
        model.goUp()
        model.filterText = "b.bin"
        model.applyFilter()
        model.selection = [try XCTUnwrap(model.filtered?.first)]
        XCTAssertEqual(model.pathNodes.map(\.path), ["", "sub", "sub/b.bin"], "a search's result lost its place")
    }

    /// An archive opened out of another says where it came from: its subtitle and location name the archive on the disk
    /// and the folders and archives inside down to it, it extracts beside that archive and Finder shows that one, and an
    /// archive inside it adds to the way. Opening an archive of its own or closing forgets it.
    func testANestedArchiveSaysWhereItCameFrom() throws {
        let outer = opened(archive("outer.zip", "zip"))
        XCTAssertNil(outer.origin)
        let sub = try XCTUnwrap(outer.node(at: "sub"))
        let file = try XCTUnwrap(sub.children.first { $0.name == "b.bin" })
        let origin = try XCTUnwrap(outer.origin(of: file))
        XCTAssertEqual(origin, ArchiveWindowModel.Origin(outer: workspace.path("outer.zip"), inner: ["sub/b.bin"]))
        _ = try workspace.makeDirectory("copy")
        let copy = archive("copy/inner.7z", "7z")
        let inner = model()
        inner.open(copy, from: origin)
        XCTAssertTrue(inner.reload())
        XCTAssertEqual(inner.subtitle, "outer.zip › sub")
        XCTAssertEqual(inner.location, AppInfo.abbreviate(workspace.path("outer.zip")) + " › sub")
        XCTAssertEqual(inner.extractionFolder, workspace.root.path)
        XCTAssertEqual(inner.revealedPath, workspace.path("outer.zip"))
        let deeper = try XCTUnwrap(inner.origin(of: try XCTUnwrap(inner.node(at: "sub")?.children.first { $0.name == "b.bin" })))
        XCTAssertEqual(deeper, ArchiveWindowModel.Origin(outer: workspace.path("outer.zip"), inner: ["sub/b.bin", "sub/b.bin"]))
        XCTAssertEqual(deeper.trail, ["outer.zip", "sub", "b.bin", "sub"])
        XCTAssertEqual(outer.extractionFolder, workspace.root.path)
        XCTAssertEqual(outer.revealedPath, workspace.path("outer.zip"))
        XCTAssertEqual(outer.subtitle, (workspace.root.path as NSString).lastPathComponent)
        inner.close()
        XCTAssertNil(inner.origin)
        inner.open(copy, from: origin)
        inner.open(copy)
        XCTAssertNil(inner.origin, "an archive of its own kept the way")
    }

    /// An archive that does not open leaves the window empty when nothing was open, and as it was otherwise.
    func testAnArchiveThatDoesNotOpen() {
        let model = model()
        model.open(workspace.path("missing.zip"))
        XCTAssertFalse(model.reload())
        XCTAssertNil(model.archivePath)
        XCTAssertNil(model.title)
        XCTAssertNil(model.subtitle)
        XCTAssertNil(model.location)
        let path = archive("kept.zip", "zip")
        model.open(path)
        XCTAssertTrue(model.reload())
        try? FileManager.default.removeItem(atPath: path)
        XCTAssertFalse(model.reload())
        XCTAssertEqual(model.archivePath, path, "the open archive was let go")
        XCTAssertEqual(model.info?.fileCount, 3)
        XCTAssertFalse(self.model().reload(), "a model with nothing to list listed")
    }

    /// Closing lets go of the archive, its password, tree, filter and selection.
    func testClosingLetsGoOfTheArchive() throws {
        let model = opened(archive("kept.zip", "zip"))
        model.password = "secret"
        model.filterText = "t"
        model.applyFilter()
        model.selection = model.root.children
        model.expanded = ["sub"]
        XCTAssertTrue(model.canPerform(.closeArchive))
        model.close()
        XCTAssertEqual(model.expanded, [])
        XCTAssertNil(model.archivePath)
        XCTAssertNil(model.info)
        XCTAssertNil(model.password)
        XCTAssertEqual(model.root.children.count, 0)
        XCTAssertNil(model.filtered)
        XCTAssertEqual(model.filterText, "")
        XCTAssertEqual(model.selection, [])
        XCTAssertNil(model.title)
        XCTAssertFalse(model.canPerform(.closeArchive))
        XCTAssertFalse(model.reload(), "a closed model listed its archive again")
    }

    /// The filter finds entries by their whole path whatever the case, Turkish letters included, in the order chosen;
    /// an empty filter shows the tree.
    func testTheFilterAndTheOrder() {
        let model = opened(archive("kept.zip", "zip"))
        model.filterText = "ÇALIŞMA"
        model.applyFilter()
        XCTAssertEqual(model.filtered?.map(\.path), ["sub/çalışma ğüş.txt"])
        model.filterText = "t"
        model.applyFilter()
        XCTAssertEqual(model.filtered?.map(\.path), ["a.txt", "sub/çalışma ğüş.txt"])
        model.sort(by: "size", ascending: true)
        model.applyFilter()
        XCTAssertEqual(model.filtered?.map(\.path), ["sub/çalışma ğüş.txt", "a.txt"], "11 bytes before 14")
        let sub = model.root.children.first { $0.name == "sub" }
        XCTAssertEqual(sub.map { names($0.children) }, ["b.bin", "çalışma ğüş.txt"].reversed(), "the tree kept its order")
        XCTAssertEqual([model.sortKey, String(model.sortAscending)], ["size", "true"])
        XCTAssertTrue(model.reload())
        let listedAgain = model.root.children.first { $0.name == "sub" }
        XCTAssertEqual(listedAgain.map { names($0.children) }, ["çalışma ğüş.txt", "b.bin"], "listed again in the order chosen")
        model.sort(by: "size", ascending: false)
        model.applyFilter()
        XCTAssertEqual(model.filtered?.map(\.path), ["a.txt", "sub/çalışma ğüş.txt"], "14 bytes before 11")
        XCTAssertFalse(model.sortAscending)
        model.filterText = ""
        model.applyFilter()
        XCTAssertNil(model.filtered)
    }

    /// A search hands the list the paths to select: while it runs, the matches still selected; once it ends, the
    /// selection it began with. An empty text with no search running, a space typed alone, keeps the selection there is.
    /// Opening an archive forgets the folders opened in the last one.
    func testASearchEndsWithTheSelectionItBeganWith() throws {
        let path = archive("kept.zip", "zip")
        let model = opened(path)
        model.selection = [try XCTUnwrap(model.root.children.first { $0.name == "a.txt" })]
        XCTAssertEqual(model.search("txt"), ["a.txt"])
        XCTAssertEqual(model.filtered?.map(\.path), ["a.txt", "sub/çalışma ğüş.txt"])
        model.selection = [try XCTUnwrap(model.filtered?.last)]
        XCTAssertEqual(model.search("ğüş"), ["sub/çalışma ğüş.txt"])
        XCTAssertEqual(model.search(""), ["a.txt"], "the search did not end with the selection it began with")
        XCTAssertEqual(model.filterText, "")
        XCTAssertNil(model.filtered)
        model.selection = [try XCTUnwrap(model.root.children.first { $0.name == "sub" })]
        XCTAssertEqual(model.search(""), ["sub"], "no search ran, yet the selection of an earlier one came back")
        model.expanded = ["sub"]
        model.open(path)
        XCTAssertEqual(model.expanded, [], "the last archive's open folders were kept")
    }

    func testTurkishLettersMatchEitherWay() {
        XCTAssertTrue(ArchiveWindowModel.matches("İstanbul.txt", "istanbul"))
        XCTAssertTrue(ArchiveWindowModel.matches("ılık.txt", "I"))
        XCTAssertTrue(ArchiveWindowModel.matches("IRMAK.txt", "I"))
        XCTAssertFalse(ArchiveWindowModel.matches("a.txt", "b"))
    }

    /// The status line says the selection, the filter's matches or the archive's size, then its format.
    func testTheStatusLine() throws {
        XCTAssertEqual(self.model().status(loc), loc.t("status_no_archive"))
        let model = opened(archive("kept.zip", "zip"))
        let info = try XCTUnwrap(model.info)
        let format = info.details
        XCTAssertEqual(model.status(loc), [loc.t("status_summary", 3, Fmt.size(info.totalSize), Fmt.size(info.totalPacked)), format]
            .joined(separator: "   •   "))
        model.filterText = "t"
        model.applyFilter()
        XCTAssertEqual(model.status(loc), [loc.t("status_matches", 2), format].joined(separator: "   •   "))
        let sub = try XCTUnwrap(model.root.children.first { $0.name == "sub" })
        model.selection = [sub] + sub.children
        XCTAssertEqual(model.status(loc), [loc.t("status_selection", 3, Fmt.size(sub.totalSize)), format].joined(separator: "   •   "),
                       "a file inside a selected folder was counted twice")
    }

    /// A solid archive says so in the language asked for, not in 7-Zip's English.
    func testTheStatusLineNamesTheFlags() {
        let model = opened(archive("solid.7z", "7z", solid: 1))
        let turkish = LocalizationManager.preview(.tr)
        XCTAssertTrue(model.status(turkish).contains(turkish.t("status_flag_solid")), model.status(turkish))
        XCTAssertFalse(model.status(turkish).contains("solid"), model.status(turkish))
    }

    /// Which commands the window allows: nothing about an archive without one, a selection's commands with one, and
    /// Quick Look for files.
    func testTheCommandsAllowed() throws {
        let empty = model()
        XCTAssertTrue(empty.canPerform(.openArchive) && empty.canPerform(.newArchive))
        XCTAssertFalse(empty.canPerform(.extractTo) || empty.canPerform(.showPreview) || empty.canPerform(.refresh))
        XCTAssertFalse(empty.canPerform(.showSettings), "the app's command was taken")

        let zip = opened(archive("kept.zip", "zip"))
        XCTAssertTrue(zip.canPerform(.extractTo) && zip.canPerform(.testArchive) && zip.canPerform(.expandAll))
        XCTAssertFalse(zip.canPerform(.extractSelectedTo) || zip.canPerform(.openSelected) || zip.canPerform(.quickLook))
        let sub = try XCTUnwrap(zip.root.children.first { $0.name == "sub" })
        zip.selection = [sub]
        XCTAssertTrue(zip.canPerform(.openSelected) && zip.canPerform(.extractSelectedTo))
        XCTAssertFalse(zip.canPerform(.quickLook), "Quick Look for a folder")
        zip.selection = [sub] + sub.children
        XCTAssertTrue(zip.canPerform(.quickLook))
    }

    func testTheOutermostOfASelection() throws {
        let model = opened(archive("kept.zip", "zip"))
        let sub = try XCTUnwrap(model.root.children.first { $0.name == "sub" })
        let file = try XCTUnwrap(model.root.children.first { $0.name == "a.txt" })
        XCTAssertEqual(ArchiveWindowModel.paths(for: [sub, file] + sub.children), ["sub", "a.txt"])

        // A file in a folder whose name only reads like a selected folder's is not inside it
        let names = ["caf\u{E9}/a.txt", "cafe\u{301}/b.txt", "deep/er/x.txt"]
        let alike = ArchiveWindowModel { path, _ in
            ArchiveInfo(path: path, kind: .other, details: "", entries: names.map { ArchiveEntry(name: $0, isDirectory: false) })
        }
        alike.open("/x.zip")
        XCTAssertTrue(alike.reload())
        let composed = try XCTUnwrap(alike.root.children.first { $0.path.unicodeScalars.count == 4 })
        let other = try XCTUnwrap(alike.root.children.first { $0.path.unicodeScalars.count == 5 }?.children.first)
        XCTAssertEqual(ArchiveWindowModel.outermost([composed, other]).count, 2, "a file beside the folder was taken as inside it")
        let deep = try XCTUnwrap(alike.root.children.first { $0.name == "deep" })
        let grandchild = try XCTUnwrap(deep.children.first?.children.first)
        XCTAssertEqual(ArchiveWindowModel.paths(for: [deep, grandchild]), ["deep"], "a file two folders down")
    }
}
