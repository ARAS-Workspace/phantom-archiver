import XCTest
@testable import PhantomArchiver

/// The info panel's facts, on real archives listed without a question: the archive's, each worked out here again from
/// the disk and the listing, and the selection's, one entry or several, in the language asked for.
@MainActor
final class ArchiveWindowInspectorTests: XCTestCase {
    private var workspace: Workspace!

    override func setUpWithError() throws {
        workspace = try Workspace()
    }

    override func tearDown() {
        workspace = nil
    }

    private func opened(_ name: String, _ options: SevenZipBridge.UpdateOptions) -> ArchiveWindowModel {
        let path = workspace.path(name)
        update(path, workspace.sources, options)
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
        XCTAssertNil(model.selectionFacts(loc))
    }

    func testTheArchivesFacts() throws {
        let model = opened("kept.zip", SevenZipBridge.UpdateOptions(format: "zip"))
        let info = try XCTUnwrap(model.info)
        let onDisk = try XCTUnwrap(FileManager.default.attributesOfItem(atPath: workspace.path("kept.zip"))[.size] as? Int64)
        let row = ArchiveWindowModel.InspectorRow.init
        XCTAssertEqual(model.archiveRows(loc), [
            row(loc.t("inspector_location"), AppInfo.abbreviate(workspace.root.path)),
            row(loc.t("inspector_archive_size"), Fmt.size(onDisk)),
            row(loc.t("inspector_format"), model.format(info, loc)),
            row(loc.t("inspector_files"), "3"),
            row(loc.t("inspector_folders"), String(info.entries.filter(\.isDirectory).count)),
            row(loc.t("inspector_total_size"), Fmt.size(info.totalSize)),
            row(loc.t("inspector_packed_size"), "\(Fmt.size(info.totalPacked)) (\(percent(info.totalPacked, info.totalSize, loc)))"),
            row(loc.t("inspector_encrypted"), loc.t("no")),
        ])
    }

    /// The facts follow the language asked for, the percentage as the language writes one: "(%68)" in Turkish.
    func testTheFactsFollowTheLanguage() throws {
        let model = opened("kept.zip", SevenZipBridge.UpdateOptions(format: "zip"))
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
        update(path, [text], SevenZipBridge.UpdateOptions(format: "zip"))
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
        update(path, workspace.sources, SevenZipBridge.UpdateOptions(format: "zip"))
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
        var options = SevenZipBridge.UpdateOptions(format: "7z", password: "secret")
        options.encryptHeaders = false
        let model = opened("locked.7z", options)
        XCTAssertEqual(model.archiveRows(loc).last?.value, loc.t("yes"))
    }

    /// One file: its name, size, packed size, date and CRC; one folder: its name, the size of what it holds, no date or
    /// CRC of its own.
    func testOneEntrysFacts() throws {
        let model = opened("kept.zip", SevenZipBridge.UpdateOptions(format: "zip"))
        let file = try XCTUnwrap(model.root.children.first { $0.name == "a.txt" })
        let entry = try XCTUnwrap(file.entry)
        model.selection = [file]
        let facts = try XCTUnwrap(model.selectionFacts(loc))
        XCTAssertEqual(facts.title, "a.txt")
        XCTAssertEqual(facts.rows.map(\.label), [loc.t("inspector_size"), loc.t("inspector_packed_size"), loc.t("inspector_modified"),
                                                 "CRC32", loc.t("inspector_encrypted")])
        XCTAssertEqual(facts.rows[0].value, Fmt.size(entry.size))
        XCTAssertEqual(facts.rows[2].value, entry.mtime)
        XCTAssertEqual(facts.rows[3].value, entry.crc)
        XCTAssertFalse(entry.crc.isEmpty)

        let sub = try XCTUnwrap(model.root.children.first { $0.name == "sub" })
        model.selection = [sub]
        let folder = try XCTUnwrap(model.selectionFacts(loc))
        XCTAssertEqual(folder.title, "sub")
        XCTAssertEqual(folder.rows.map(\.label), [loc.t("inspector_size"), loc.t("inspector_packed_size"), loc.t("inspector_encrypted")])
        XCTAssertEqual(folder.rows[0].value, Fmt.size(sub.children.reduce(0) { $0 + ($1.entry?.size ?? 0) }))
    }

    /// Several entries: their number, and the size of what they hold, a file inside a selected folder counted once.
    func testSeveralEntriesFacts() throws {
        let model = opened("kept.zip", SevenZipBridge.UpdateOptions(format: "zip"))
        let sub = try XCTUnwrap(model.root.children.first { $0.name == "sub" })
        model.selection = [sub] + sub.children
        let facts = try XCTUnwrap(model.selectionFacts(loc))
        XCTAssertEqual(facts.title, loc.t("inspector_selected_count", 3))
        XCTAssertEqual(facts.rows.map(\.value).first, Fmt.size(sub.totalSize))
        XCTAssertEqual(facts.rows.count, 2)
    }
}
