import XCTest
@testable import PhantomArchiver

/// The listing the window shows: 7-Zip's listing turned into ArchiveInfo the way the 7zz -slt parser used to.
final class ArchiveReaderTests: XCTestCase {
    private var workspace: Workspace!

    override func setUpWithError() throws {
        workspace = try Workspace()
    }

    override func tearDown() {
        workspace = nil
    }

    private func info(_ archive: String, password: String? = nil, file: StaticString = #filePath, line: UInt = #line) -> ArchiveInfo? {
        guard case .ok(let info) = ArchiveReader.list(archive, password: password) else {
            XCTFail("\(archive) did not list", file: file, line: line)
            return nil
        }
        return info
    }

    func testSevenZipDetailsAndEntries() throws {
        let archive = workspace.path("plain.7z")
        create(archive, workspace.sources, SevenZipBridge.CreateOptions(format: "7z", solid: 1))
        let info = try XCTUnwrap(info(archive))

        XCTAssertEqual(info.formatName, "7z")
        XCTAssertTrue(info.solid)
        XCTAssertEqual(info.volumes, 1)
        XCTAssertEqual(info.fileCount, 3)

        let binary = try XCTUnwrap(info.entries.first { $0.name == "sub/b.bin" })
        XCTAssertEqual(binary.size, 1 << 20)
        XCTAssertNotNil(binary.crc.range(of: #"^[0-9A-F]{8}$"#, options: .regularExpression), binary.crc)
        XCTAssertNotNil(binary.mtime.range(of: #"^\d{4}-\d{2}-\d{2} \d{2}:\d{2}:\d{2}$"#, options: .regularExpression), binary.mtime)

        let folder = try XCTUnwrap(info.entries.first { $0.name == "sub" })
        XCTAssertTrue(folder.isDirectory)
    }

    func testCompressedTarIsShownAsTar() throws {
        let tar = workspace.path("pack.tar")
        create(tar, workspace.sources, SevenZipBridge.CreateOptions(format: "tar"))
        let archive = workspace.path("pack.tgz")
        create(archive, [tar], SevenZipBridge.CreateOptions(format: "gzip"))

        let info = try XCTUnwrap(info(archive))
        XCTAssertEqual(info.formatName, "tar + gzip")
        XCTAssertFalse(info.solid)
    }

    /// A compressed tar whose tar would unpack past the space allowed for it is said not to list in the app's words, as
    /// an extraction of one says it: the library's English text was shown when it was opened.
    func testACompressedTarPastTheSpaceAllowedIsSaidInTheAppsWords() throws {
        let tar = workspace.path("pack.tar")
        create(tar, workspace.sources, SevenZipBridge.CreateOptions(format: "tar"))
        let archive = workspace.path("pack.tgz")
        create(archive, [tar], SevenZipBridge.CreateOptions(format: "gzip"))
        sevenzip_set_scratch_limit(1024)
        defer { sevenzip_set_scratch_limit(0) }
        guard case .error(let result) = ArchiveReader.list(archive, password: nil) else { return XCTFail("it listed") }
        XCTAssertTrue(result.errorSummary.contains(loc.t("compressed_tar_no_space")), result.errorSummary)
        XCTAssertFalse(result.notArchive)
    }

    func testEncryptedHeadersAskForThePassword() throws {
        let archive = workspace.path("secret.7z")
        var options = SevenZipBridge.CreateOptions(format: "7z", password: "pw")
        options.encryptHeaders = true
        create(archive, workspace.sources, options)

        guard case .wrongPassword = ArchiveReader.list(archive, password: nil) else {
            return XCTFail("an archive with encrypted headers listed without a password")
        }
        let info = try XCTUnwrap(info(archive, password: "pw"))
        XCTAssertTrue(info.headersEncrypted)
        XCTAssertTrue(info.hasEncryptedFiles)
    }

    /// The format shown follows what 7-Zip finds inside, not the name: a ZIP named .rar reads as ZIP.
    func testTheFormatFollowsTheContent() throws {
        let archive = workspace.path("named.rar")
        create(archive, workspace.sources, SevenZipBridge.CreateOptions(format: "zip"))
        XCTAssertEqual(try XCTUnwrap(info(archive)).formatName, "ZIP")
    }

    /// A RAR 4 archive is named RAR 4. rar 7 writes only RAR 5, so the archive is written by hand (Rar4Archive); 7-Zip
    /// lists its file and extracts it as it was, so the archive is the format 7-Zip reads.
    func testARar4ArchiveIsNamedRar4() throws {
        let archive = workspace.path("old.rar"), contents = Data("hello rar 4\n".utf8)
        try Rar4Archive.stored([("a.txt", contents)]).write(to: URL(fileURLWithPath: archive))
        let info = try XCTUnwrap(info(archive))
        XCTAssertEqual(info.formatName, "RAR 4")
        XCTAssertEqual(info.entries.map(\.name), ["a.txt"])
        XCTAssertEqual(info.entries.first?.size, Int64(contents.count))
        let out = try workspace.makeDirectory("old-out")
        XCTAssertEqual(run(.extract(archive: archive, destination: out, items: nil, overwrite: .overwrite, password: nil)).code, .ok)
        XCTAssertEqual(try Data(contentsOf: URL(fileURLWithPath: "\(out)/a.txt")), contents)
    }

    func testNotAnArchiveIsReportedAsSuch() {
        guard case .error(let result) = ArchiveReader.list(workspace.path("src/a.txt"), password: nil) else {
            return XCTFail("a text file listed")
        }
        XCTAssertTrue(result.notArchive)
        XCTAssertFalse(result.ok)
    }
}
