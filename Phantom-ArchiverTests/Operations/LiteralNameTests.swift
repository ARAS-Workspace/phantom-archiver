import XCTest
@testable import PhantomArchiver

/// Names and paths are taken as they are written, through the app's own flows. A name with "*" or "?" in it, which
/// macOS allows, names that one item: extracting it or archiving it with "delete after" touches it alone, never the
/// items it would match as a wildcard, and a "*" in a parent folder's name matches nothing else. A "*" in the
/// destination stays.
final class LiteralNameTests: XCTestCase {
    private var workspace: Workspace!

    /// One name with each wildcard, and the items each would match
    private let names = ["a*.txt", "a1.txt", "a2.txt", "b?.txt", "bx.txt"]

    override func setUpWithError() throws {
        workspace = try Workspace()
        _ = try workspace.makeDirectory("names")
        for name in names { try Data(name.utf8).write(to: workspace.url("names/\(name)")) }
        setDebugAnswers()
    }

    override func tearDown() {
        clearDebugAnswers()
        try? FileManager.default.removeItem(atPath: Ops.testTrash)
        workspace = nil
    }

    private func listed(_ path: String) throws -> ArchiveInfo {
        guard case .ok(let info) = ArchiveReader.list(path, password: nil) else { throw XCTSkip("\(path) did not list") }
        return info
    }

    private func entries(_ path: String) -> [String] {
        ((try? listed(path)).map { $0.entries.map(\.name) } ?? []).sorted()
    }

    /// An archive of `format` holding `items` of the names; a wildcard among them matches only items that are in it
    /// anyway.
    private func sevenZip(_ format: String, _ items: [String]) throws -> ArchiveInfo {
        let path = workspace.path("names.\(format)")
        create(path, items.map { workspace.path("names/\($0)") }, SevenZipBridge.CreateOptions(format: format))
        XCTAssertEqual(entries(path), items.sorted(), "7-Zip wrote the archive as asked")
        return try listed(path)
    }

    // MARK: Wildcard characters

    /// Extracting the selected "a*.txt", as the window, a drag and opening an item do, wrote a1.txt and a2.txt too.
    func testExtractingANameWithAWildcardExtractsItAlone() throws {
        let info = try sevenZip("zip", names)
        let destination = try workspace.makeDirectory("out")
        let extraction = Ops.Extraction(info: info, names: ["a*.txt"], dest: destination)
        XCTAssertTrue(finished { Ops.extract(extraction, password: nil, host: nil, completion: $0) })
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: destination).sorted(), ["a*.txt"])
    }

    /// Archiving "a*.txt" with "delete source files after archiving" archived and deleted a1.txt and a2.txt too.
    func testDeletingAfterArchivingDeletesTheChosenFileAlone() throws {
        var options = CompressOptions(archivePath: workspace.path("after.zip"), format: .zip)
        options.deleteAfter = true
        let created = compress([workspace.path("names/a*.txt")], options)
        XCTAssertTrue(created.ok)
        XCTAssertEqual(entries(created.path), ["a*.txt"])
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: workspace.path("names")).sorted(),
                       ["a1.txt", "a2.txt", "b?.txt", "bx.txt"])
    }

    // MARK: Paths

    /// Extracting into a folder with "*" in its name wrote into a folder named after the archive instead, which the
    /// overwrite question and the quarantine never looked at.
    func testADestinationWithAStarIsTheFolderWrittenInto() throws {
        let info = try sevenZip("zip", ["bx.txt"])
        let destination = try workspace.makeDirectory("out*star")
        XCTAssertTrue(finished { Ops.extract(.init(info: info, names: nil, dest: destination), password: nil, host: nil, completion: $0) })
        let written = (try? FileManager.default.contentsOfDirectory(atPath: workspace.root.path)) ?? []
        XCTAssertTrue(workspace.exists("out*star/bx.txt"), "\(written)")
    }

    // MARK: rar

    /// rar reads every name and path it is given as a pattern, and has no switch to stop it, so a name or path with
    /// "*", "?" or a line break in it never goes to rar: the app says so instead, and the archive and the files stay
    /// as they were. rar deleted a1.txt and a2.txt with "a*.txt", added them with it, and archived and deleted them
    /// with "delete source files after archiving".
    private func usingRar() throws -> RarTool {
        let tool = try RarTool.locate()
        let defaults = UserDefaults.standard
        let arguments = defaults.volatileDomain(forName: UserDefaults.argumentDomain)
        defaults.removeVolatileDomain(forName: UserDefaults.argumentDomain)
        defaults.setVolatileDomain(arguments.merging(["RarPath": tool.url.path]) { $1 }, forName: UserDefaults.argumentDomain)
        addTeardownBlock {
            defaults.removeVolatileDomain(forName: UserDefaults.argumentDomain)
            defaults.setVolatileDomain(arguments, forName: UserDefaults.argumentDomain)
        }
        return tool
    }

    /// Archiving with rar names the first part of the path with a wildcard character, a parent folder's too, and
    /// writes and deletes nothing.
    func testRarIsNeverGivenAPathWithAWildcardToArchive() throws {
        _ = try usingRar()
        _ = try workspace.makeDirectory("x*y")
        try Data("in".utf8).write(to: workspace.url("x*y/in.txt"))
        for (item, named) in [("names/a*.txt", "a*.txt"), ("x*y/in.txt", "x*y")] {
            var options = CompressOptions(archivePath: workspace.path("out.rar"), format: .rar5)
            options.deleteAfter = true
            var created = (ok: true, path: "")
            let told = printed { created = compress([workspace.path(item)], options) }
            XCTAssertFalse(created.ok, item)
            XCTAssertTrue(told.contains(loc.t("rar_wildcard_compress", named)), told)
            XCTAssertFalse(workspace.exists("out.rar"), item)
        }
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: workspace.path("names")).sorted(), names.sorted())
        XCTAssertTrue(workspace.exists("x*y/in.txt"))
    }

    /// A carriage return and line feed, which Swift counts as one character, a carriage return alone, and a "*" or "?"
    /// followed by a combining mark, which a name written decomposed can hold, are found as well, in any item: rar
    /// still reads them as line breaks and as a wildcard, and they passed the guard.
    func testRarIsNeverGivenALineBreakOrAWildcardThatCombines() throws {
        XCTAssertEqual(Ops.rarPattern(in: ["a1.txt\r\na2.txt"]), "a1.txt\r\na2.txt")
        XCTAssertEqual(Ops.rarPattern(in: ["/x/a*\u{301}.txt"]), "a*\u{301}.txt")
        XCTAssertEqual(Ops.rarPattern(in: ["/x/b?\u{FE0F}.txt"]), "b?\u{FE0F}.txt")
        // Every item, and a carriage return alone, which rar's list reads as a line break too
        XCTAssertEqual(Ops.rarPattern(in: ["/x/ok.txt", "/x/a\rb.txt"]), "a\rb.txt")
        XCTAssertNil(Ops.rarPattern(in: ["/x/ok.txt", "/x/sub/b.txt"]))
    }
}
