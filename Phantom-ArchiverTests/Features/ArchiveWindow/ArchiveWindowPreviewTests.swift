import XCTest
@testable import PhantomArchiver

/// The preview panel's subject and facts, on real archives listed without a question, as Finder's preview shows one
/// subject: the selection, one entry or several; with nothing selected the folder shown, or at the top the archive,
/// whose facts are each worked out here again from the disk and the listing; in the language asked for, with the
/// commands its buttons extract by.
@MainActor
final class ArchiveWindowPreviewTests: XCTestCase {
    private var workspace: Workspace!

    override func setUpWithError() throws {
        workspace = try Workspace()
    }

    override func tearDown() {
        workspace = nil
    }

    private func opened(_ name: String, _ options: SevenZipBridge.CreateOptions) -> ArchiveWindowModel {
        let path = workspace.path(name)
        create(path, workspace.sources, options)
        let model = ArchiveWindowModel { path, _ in
            guard case .ok(let info) = ArchiveReader.list(path, password: nil) else { return nil }
            return info
        }
        model.open(path)
        XCTAssertTrue(model.reload())
        return model
    }

    private func percent(_ part: Int64, _ whole: Int64, _ loc: LocalizationManager) -> String {
        loc.t("progress_percent", Int((Double(part) / Double(whole) * 100 + 1e-9).rounded(.down)))
    }

    func testNothingWithoutAnArchive() {
        let model = ArchiveWindowModel { _, _ in nil }
        XCTAssertEqual(model.archiveRows(loc), [])
        XCTAssertNil(model.preview(loc))
    }

    /// With nothing selected at the top the archive is the subject, as Finder's preview shows the folder a window is in:
    /// its icon, name and facts, and the buttons that extract it.
    func testWithNothingSelectedTheArchiveIsShown() throws {
        let model = opened("kept.zip", SevenZipBridge.CreateOptions(format: "zip"))
        let preview = try XCTUnwrap(model.preview(loc))
        XCTAssertEqual(preview.icon, .archive("kept.zip"))
        XCTAssertEqual(preview.title, "kept.zip")
        XCTAssertEqual(preview.rows, model.archiveRows(loc))
        XCTAssertEqual(preview.extracts, [.extractHere, .extractTo])
    }

    /// With nothing selected inside a folder the folder shown is the subject, with no button: no command extracts a
    /// folder of the archive as a whole.
    func testWithNothingSelectedTheFolderShownIsShown() throws {
        let model = opened("kept.zip", SevenZipBridge.CreateOptions(format: "zip"))
        model.enter(try XCTUnwrap(model.root.children.first { $0.name == "sub" }))
        let preview = try XCTUnwrap(model.preview(loc))
        XCTAssertEqual(preview.icon, .folder)
        XCTAssertEqual(preview.title, "sub")
        XCTAssertEqual(preview.rows.map(\.label), [loc.t("inspector_size"), loc.t("inspector_packed_size"), loc.t("inspector_encrypted")])
        XCTAssertEqual(preview.extracts, [])
    }

    func testTheArchivesFacts() throws {
        let model = opened("kept.zip", SevenZipBridge.CreateOptions(format: "zip"))
        let info = try XCTUnwrap(model.info)
        let onDisk = try XCTUnwrap(FileManager.default.attributesOfItem(atPath: workspace.path("kept.zip"))[.size] as? Int64)
        let row = ArchiveWindowModel.PreviewRow.init
        XCTAssertEqual(model.archiveRows(loc), [
            row(loc.t("inspector_location"), AppInfo.abbreviate(workspace.root.path)),
            row(loc.t("inspector_archive_size"), Fmt.size(onDisk)),
            row(loc.t("inspector_format"), model.format(info, loc)),
            row(loc.t("inspector_files"), "3"),
            row(loc.t("inspector_folders"), "1"),
            row(loc.t("inspector_total_size"), Fmt.size(info.totalSize)),
            row(loc.t("inspector_packed_size"), "\(Fmt.size(info.totalPacked)) (\(percent(info.totalPacked, info.totalSize, loc)))"),
            row(loc.t("inspector_encrypted"), loc.t("no")),
        ])
    }

    /// The folders are those the list shows, the ones an archive names only in its files' paths among them: a ZIP of
    /// a/b/c.txt, a/d.txt and e.txt has two, a and a/b. It said none, counting the folder entries alone.
    func testTheFoldersAreTheListsFolders() throws {
        let path = workspace.path("nofolders.zip")
        try HostileArchive.zip([.file("a/b/c.txt"), .file("a/d.txt"), .file("e.txt")]).write(to: URL(fileURLWithPath: path))
        let model = ArchiveWindowModel { path, _ in
            guard case .ok(let info) = ArchiveReader.list(path, password: nil) else { return nil }
            return info
        }
        model.open(path)
        XCTAssertTrue(model.reload())
        let folders = model.archiveRows(loc).first { $0.label == loc.t("inspector_folders") }
        XCTAssertEqual(folders?.value, "2")
    }

    /// The facts follow the language asked for, the percentage as the language writes one: "(%68)" in Turkish.
    func testTheFactsFollowTheLanguage() throws {
        let model = opened("kept.zip", SevenZipBridge.CreateOptions(format: "zip"))
        let turkish = LocalizationManager.preview(.tr)
        let info = try XCTUnwrap(model.info)
        let rows = model.archiveRows(turkish)
        XCTAssertEqual(rows.first?.label, turkish.t("inspector_location"))
        XCTAssertEqual(rows.last?.value, turkish.t("no"))
        XCTAssertEqual(rows[6].value, "\(Fmt.size(info.totalPacked)) (%\(Int((Double(info.totalPacked) / Double(info.totalSize) * 100).rounded(.down))))")
    }

    /// A small archive of text that packs well: its size on the disk is not what its entries pack to, and their share
    /// is rounded down: "(2%)" for 2.4%.
    func testTheDisksSizeAndAShareRoundedDown() throws {
        let text = workspace.path("repeat.txt")
        try Data(repeating: UInt8(ascii: "a"), count: 10_000).write(to: URL(fileURLWithPath: text))
        let path = workspace.path("small.zip")
        create(path, [text], SevenZipBridge.CreateOptions(format: "zip"))
        let model = ArchiveWindowModel { path, _ in
            guard case .ok(let info) = ArchiveReader.list(path, password: nil) else { return nil }
            return info
        }
        model.open(path)
        XCTAssertTrue(model.reload())
        let info = try XCTUnwrap(model.info)
        let onDisk = try XCTUnwrap(FileManager.default.attributesOfItem(atPath: path)[.size] as? Int64)
        XCTAssertNotEqual(Fmt.size(onDisk), Fmt.size(info.totalPacked), "the archive cannot tell its size from its entries'")
        let rows = model.archiveRows(loc)
        XCTAssertEqual(rows[1].value, Fmt.size(onDisk))
        let share = Double(info.totalPacked) / Double(info.totalSize) * 100
        XCTAssertNotEqual(share, share.rounded(), "a whole share cannot tell rounding down from up")
        XCTAssertEqual(rows[6].value, "\(Fmt.size(info.totalPacked)) (\(loc.t("progress_percent", Int(share.rounded(.down)))))")
    }

    /// The size on the disk is read through what the model is given, as the previews give one with no file.
    func testTheDisksSizeIsReadAsTheModelIsGiven() throws {
        let path = workspace.path("kept.zip")
        create(path, workspace.sources, SevenZipBridge.CreateOptions(format: "zip"))
        var asked: [String] = []
        let model = ArchiveWindowModel(list: { path, _ in
            guard case .ok(let info) = ArchiveReader.list(path, password: nil) else { return nil }
            return info
        }, size: { asked.append($0); return 123_456_789 })
        model.open(path)
        XCTAssertTrue(model.reload())
        XCTAssertEqual(model.archiveRows(loc)[1].value, Fmt.size(123_456_789))
        XCTAssertEqual(asked, [path])
    }

    func testAnEncryptedArchiveSaysSo() {
        var options = SevenZipBridge.CreateOptions(format: "7z", password: "secret")
        options.encryptHeaders = false
        let model = opened("locked.7z", options)
        XCTAssertEqual(model.archiveRows(loc).last?.value, loc.t("yes"))
    }

    /// One file: its type's icon, its name, size, packed size, date and CRC; one folder: the folder icon, its name, the
    /// size of what it holds, no date or CRC of its own. Both extract by the selection's commands.
    func testOneEntrysFacts() throws {
        let model = opened("kept.zip", SevenZipBridge.CreateOptions(format: "zip"))
        let file = try XCTUnwrap(model.root.children.first { $0.name == "a.txt" })
        let entry = try XCTUnwrap(file.entry)
        model.selection = [file]
        let facts = try XCTUnwrap(model.preview(loc))
        XCTAssertEqual(facts.icon, .file("a.txt"))
        XCTAssertEqual(facts.extracts, [.extractSelectedHere, .extractSelectedTo])
        XCTAssertEqual(facts.title, "a.txt")
        XCTAssertEqual(facts.rows.map(\.label), [loc.t("inspector_size"), loc.t("inspector_packed_size"), loc.t("inspector_modified"),
                                                 "CRC32", loc.t("inspector_encrypted")])
        XCTAssertEqual(facts.rows[0].value, Fmt.size(entry.size))
        XCTAssertEqual(facts.rows[2].value, entry.mtime)
        XCTAssertEqual(facts.rows[3].value, entry.crc)
        XCTAssertFalse(entry.crc.isEmpty)

        let sub = try XCTUnwrap(model.root.children.first { $0.name == "sub" })
        model.selection = [sub]
        let folder = try XCTUnwrap(model.preview(loc))
        XCTAssertEqual(folder.icon, .folder)
        XCTAssertEqual(folder.title, "sub")
        XCTAssertEqual(folder.rows.map(\.label), [loc.t("inspector_size"), loc.t("inspector_packed_size"), loc.t("inspector_encrypted")])
        XCTAssertEqual(folder.rows[0].value, Fmt.size(sub.children.reduce(0) { $0 + ($1.entry?.size ?? 0) }))
    }

    /// Several entries: the icon of several documents, their number, the size of what they hold, a file inside a
    /// selected folder counted once, and the span of their dates, from the earliest to the latest, one date when they
    /// share it, as Finder's preview shows for several items.
    func testSeveralEntriesFacts() throws {
        let gregorian = Calendar(identifier: .gregorian)
        for (source, year) in zip(workspace.sources, [2020, 2022]) {
            let date = try XCTUnwrap(DateComponents(calendar: gregorian, year: year, month: 6, day: 1).date)
            let inside = (try? FileManager.default.subpathsOfDirectory(atPath: source)) ?? []
            for path in [source] + inside.map({ "\(source)/\($0)" }) {
                try FileManager.default.setAttributes([.modificationDate: date], ofItemAtPath: path)
            }
        }
        let model = opened("kept.zip", SevenZipBridge.CreateOptions(format: "zip"))
        let sub = try XCTUnwrap(model.root.children.first { $0.name == "sub" })
        model.selection = [sub] + sub.children
        let facts = try XCTUnwrap(model.preview(loc))
        XCTAssertEqual(facts.icon, .several)
        XCTAssertEqual(facts.extracts, [.extractSelectedHere, .extractSelectedTo])
        XCTAssertEqual(facts.title, loc.t("inspector_selected_count", 3))
        XCTAssertEqual(facts.rows.map(\.label), [loc.t("inspector_size"), loc.t("inspector_packed_size"), loc.t("inspector_modified")])
        XCTAssertEqual(facts.rows.first?.value, Fmt.size(sub.totalSize))
        XCTAssertEqual(facts.rows.last?.value, try XCTUnwrap(sub.entry?.mtime), "one date shared is shown once")
        model.selection = [try XCTUnwrap(model.root.children.first { $0.name == "a.txt" }), sub]
        let dates = model.selection.compactMap { $0.entry?.mtime }.sorted()
        XCTAssertNotEqual(dates.first, dates.last, "the entries' dates do not differ")
        XCTAssertEqual(try XCTUnwrap(model.preview(loc)).rows.last?.value, "\(dates[0]) – \(dates[1])")
    }

    /// A file whose packed size 7-Zip does not know (any but the first of a solid block) shows no packed size, alone or
    /// among a selection: it read Zero KB (0%).
    func testAPackedSizeNotKnownIsLeftOut() throws {
        let path = workspace.path("solid.7z")
        create(path, workspace.sources, SevenZipBridge.CreateOptions(format: "7z", solid: 1))
        let model = ArchiveWindowModel { path, _ in
            guard case .ok(let info) = ArchiveReader.list(path, password: nil) else { return nil }
            return info
        }
        model.open(path)
        XCTAssertTrue(model.reload())
        var files: [Node] = []
        func walk(_ node: Node) { node.children.forEach { $0.isDir ? walk($0) : files.append($0) } }
        walk(model.root)
        let unknown = try XCTUnwrap(files.first { $0.entry?.packedSize == 0 && $0.totalSize > 0 }, "every file has a packed size")
        let packedLabel = loc.t("inspector_packed_size")
        model.selection = [unknown]
        XCTAssertEqual(model.preview(loc)?.rows.contains { $0.label == packedLabel }, false, "one file")
        model.selection = files
        XCTAssertEqual(model.preview(loc)?.rows.contains { $0.label == packedLabel }, false, "a selection holding it")
        let known = try XCTUnwrap(files.first { $0.entry?.packedSize ?? 0 > 0 })
        model.selection = [known]
        XCTAssertEqual(model.preview(loc)?.rows.contains { $0.label == packedLabel }, true, "a file of known packed size")
    }
}
