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
        update(path, workspace.sources, SevenZipBridge.UpdateOptions(format: format, solid: solid))
        return path
    }

    /// A TAR of the sources, compressed by gzip, as Create Archive makes one.
    private func compressedTar() -> String {
        let tar = archive("kept.tar", "tar")
        let path = workspace.path("kept.tar.gz")
        update(path, [tar], SevenZipBridge.UpdateOptions(format: "gzip"))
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
        XCTAssertTrue(model.canPerform(.closeArchive))
        model.close()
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

    /// Which commands the window allows: nothing about an archive without one, a selection's commands with one, Quick
    /// Look for files, and no change to a compressed TAR.
    func testTheCommandsAllowed() throws {
        let empty = model()
        XCTAssertTrue(empty.canPerform(.openArchive) && empty.canPerform(.addFiles))
        XCTAssertFalse(empty.canPerform(.extractTo) || empty.canPerform(.showInfo) || empty.canPerform(.refresh))
        XCTAssertFalse(empty.canPerform(.showSettings), "the app's command was taken")

        let zip = opened(archive("kept.zip", "zip"))
        XCTAssertTrue(zip.canPerform(.extractTo) && zip.canPerform(.testArchive) && zip.canPerform(.expandAll))
        XCTAssertFalse(zip.canPerform(.deleteSelected) || zip.canPerform(.openSelected) || zip.canPerform(.quickLook))
        let sub = try XCTUnwrap(zip.root.children.first { $0.name == "sub" })
        zip.selection = [sub]
        XCTAssertTrue(zip.canPerform(.deleteSelected) && zip.canPerform(.extractSelectedTo))
        XCTAssertFalse(zip.canPerform(.quickLook), "Quick Look for a folder")
        zip.selection = [sub] + sub.children
        XCTAssertTrue(zip.canPerform(.quickLook))

        let tgz = opened(compressedTar())
        tgz.selection = tgz.root.children
        XCTAssertFalse(tgz.canPerform(.addFiles) || tgz.canPerform(.deleteSelected))
        XCTAssertTrue(tgz.canPerform(.extractSelectedHere))
    }

    /// An archive in volumes cannot be changed (7-Zip answers "Not implemented", rar refuses to modify a volume), yet
    /// Add and Delete were offered for it and ended in the engine's error.
    func testAVolumeSetTakesNoAdditionsOrDeletionsIsAKnownIssue() throws {
        var options = SevenZipBridge.UpdateOptions(format: "7z")
        options.volumeSize = 256 * 1024
        update(workspace.path("parts.7z"), workspace.sources, options)
        let parts = opened(workspace.path("parts.7z.001"))
        XCTAssertTrue(parts.info?.details.contains("volume") == true, "listed as one archive in volumes")
        parts.selection = parts.root.children
        XCTAssertTrue(parts.canPerform(.extractSelectedHere))
        XCTExpectFailure("a volume set is offered for changes")
        XCTAssertFalse(parts.info?.supportsModification ?? true)
        XCTAssertFalse(parts.canPerform(.addFiles) || parts.canPerform(.deleteSelected))
    }

    func testTheOutermostOfASelection() throws {
        let model = opened(archive("kept.zip", "zip"))
        let sub = try XCTUnwrap(model.root.children.first { $0.name == "sub" })
        let file = try XCTUnwrap(model.root.children.first { $0.name == "a.txt" })
        XCTAssertEqual(ArchiveWindowModel.paths(for: [sub, file] + sub.children), ["sub", "a.txt"])
    }
}
