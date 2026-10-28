import XCTest
@testable import PhantomArchiver

/// A name with "*" or "?" in it, which macOS allows, names that one item: deleting, extracting or adding it through the
/// app's own flows touches it alone, never the items the name would match as a wildcard. 7-Zip and rar both read the
/// names they are given as wildcards unless told otherwise (7-Zip has -spd; rar has no such switch).
final class LiteralNameTests: XCTestCase {
    private var workspace: Workspace!
    private var savedArguments: [String: Any]?

    /// One name with each wildcard, and the items each would match
    private let names = ["a*.txt", "a1.txt", "a2.txt", "b?.txt", "bx.txt"]

    override func setUpWithError() throws {
        workspace = try Workspace()
        savedArguments = UserDefaults.standard.volatileDomain(forName: UserDefaults.argumentDomain)
        _ = try workspace.makeDirectory("names")
        for name in names { try Data(name.utf8).write(to: workspace.url("names/\(name)")) }
        setDebugAnswers()
    }

    override func tearDown() {
        clearDebugAnswers()
        if let savedArguments {
            UserDefaults.standard.removeVolatileDomain(forName: UserDefaults.argumentDomain)
            UserDefaults.standard.setVolatileDomain(savedArguments, forName: UserDefaults.argumentDomain)
        }
        workspace = nil
    }

    /// An archive of `format` holding `items` of the sources, written by 7-Zip from their folder.
    private func sevenZip(_ format: String, _ items: [String]) throws -> ArchiveInfo {
        let path = workspace.path("names.\(format)")
        // A wildcard among them matches only items that are in the archive anyway
        update(path, items.map { workspace.path("names/\($0)") }, SevenZipBridge.UpdateOptions(format: format))
        let info = try listed(path)
        XCTAssertEqual(entries(info), items.sorted(), "7-Zip wrote the archive as asked")
        return info
    }

    /// A RAR archive holding `items` of the sources, written by RARLAB's rar from a UTF-8 list, which the app's rar
    /// points to from now on.
    private func rar(_ items: [String]) throws -> ArchiveInfo {
        let tool = try RarTool.locate()
        UserDefaults.standard.setVolatileDomain((savedArguments ?? [:]).merging(["RarPath": tool.url.path]) { $1 },
                                                forName: UserDefaults.argumentDomain)
        // A wildcard among them matches only items that are in the archive anyway
        try Data(items.map { "\($0)\n" }.joined().utf8).write(to: workspace.url("list.txt"))
        let result = try tool.run(["a", "-y", "-scfl", workspace.path("names.rar"), "@" + workspace.path("list.txt")],
                                  in: workspace.path("names"))
        XCTAssertEqual(result.status, 0, result.output)
        let info = try listed(workspace.path("names.rar"))
        XCTAssertEqual(entries(info), items.sorted(), "rar wrote the archive as asked")
        return info
    }

    private func listed(_ path: String) throws -> ArchiveInfo {
        guard case .ok(let info) = ArchiveReader.list(path, password: nil) else { throw XCTSkip("\(path) did not list") }
        return info
    }

    private func entries(_ info: ArchiveInfo) -> [String] {
        ((try? listed(info.path)).map { $0.entries.map(\.name) } ?? []).sorted()
    }

    // MARK: 7-Zip

    /// Deleting "a*.txt" and "b?.txt" deleted a1.txt, a2.txt and bx.txt with them.
    func testSevenZipDeletesANameWithAWildcardAloneIsAKnownIssue() throws {
        for format in ["zip", "7z"] {
            let info = try sevenZip(format, names)
            XCTAssertTrue(finished { Ops.delete(info: info, names: ["a*.txt", "b?.txt"], password: nil, host: nil, completion: $0) })
            XCTExpectFailure("7-Zip reads the names as wildcards")
            XCTAssertEqual(entries(info), ["a1.txt", "a2.txt", "bx.txt"], format)
        }
    }

    /// Extracting the selected "a*.txt", as the window, a drag and opening an item do, wrote a1.txt and a2.txt too.
    func testSevenZipExtractsANameWithAWildcardAloneIsAKnownIssue() throws {
        let info = try sevenZip("zip", names)
        let destination = try workspace.makeDirectory("out")
        let request = Ops.Extraction(info: info, names: ["a*.txt"], dest: destination)
        XCTAssertTrue(finished { Ops.extract(request, password: nil, host: nil, completion: $0) })
        XCTExpectFailure("7-Zip reads the names as wildcards")
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: destination).sorted(), ["a*.txt"])
    }

    /// Adding the file "a*.txt" from disk added a1.txt and a2.txt from its folder too.
    func testSevenZipAddsAFileWithAWildcardAloneIsAKnownIssue() throws {
        let info = try sevenZip("zip", ["bx.txt"])
        XCTAssertTrue(finished { Ops.add(info: info, items: [workspace.path("names/a*.txt")], password: nil, host: nil, completion: $0) })
        XCTExpectFailure("7-Zip reads the sources' names as wildcards")
        XCTAssertEqual(entries(info), ["a*.txt", "bx.txt"])
    }

    // MARK: rar

    /// Deleting "a*.txt" from a RAR archive deleted a1.txt and a2.txt with it.
    func testRarNeverDeletesTheItemsAWildcardMatchesIsAKnownIssue() throws {
        let info = try rar(names)
        _ = finished { Ops.delete(info: info, names: ["a*.txt"], password: nil, host: nil, completion: $0) }
        XCTExpectFailure("rar reads the names in its list as wildcards")
        XCTAssertTrue(Set(entries(info)).isSuperset(of: ["a1.txt", "a2.txt"]), "\(entries(info))")
    }

    /// Adding the file "a*.txt" to a RAR archive added a1.txt and a2.txt from its folder too.
    func testRarNeverAddsTheFilesAWildcardMatchesIsAKnownIssue() throws {
        let info = try rar(["bx.txt"])
        _ = finished { Ops.add(info: info, items: [workspace.path("names/a*.txt")], password: nil, host: nil, completion: $0) }
        XCTExpectFailure("rar reads the files it is given as wildcards")
        XCTAssertFalse(entries(info).contains("a1.txt"), "\(entries(info))")
    }
}
