import XCTest
@testable import PhantomArchiver

/// Moving items inside an archive into another folder, as a drag inside the archive window does: each item keeps its
/// name, a folder goes with everything in it, and the archive is listed again to see it done. Nothing is written when
/// the move cannot be made: an archive in volumes or a compressed tar, a folder into itself, two items of one name, a
/// rar name it would read as a pattern, or too little free space. A name already taken asks Replace or Cancel.
final class MoveOperationTests: XCTestCase {
    private var workspace: Workspace!
    private var savedArguments: [String: Any] = [:]
    private var savedFreeBytes: ((String) -> Int64?)!
    private var savedDeleteReplaced: ((ArchiveInfo, [String], String?, NSWindow?, @escaping (Bool, String?) -> Void) -> Void)!

    override func setUpWithError() throws {
        workspace = try Workspace()
        for (path, text) in [("docs/a.txt", "a"), ("docs/sub/b.txt", "bb"), ("top.txt", "top"), ("x/keep.txt", "keep")] {
            let url = workspace.url("tree/\(path)")
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data(text.utf8).write(to: url)
        }
        savedFreeBytes = Ops.freeBytes
        savedDeleteReplaced = Ops.deleteReplaced
        setDebugAnswers()
    }

    override func tearDown() {
        clearDebugAnswers()
        Ops.freeBytes = savedFreeBytes
        Ops.deleteReplaced = savedDeleteReplaced
        let defaults = UserDefaults.standard
        defaults.removeVolatileDomain(forName: UserDefaults.argumentDomain)
        defaults.setVolatileDomain(savedArguments, forName: UserDefaults.argumentDomain)
        workspace = nil
    }

    /// The formats the app changes, rar with RARLAB's tool when it is there.
    private func formats() -> [String] {
        guard let rar = try? RarTool.locate() else { return ["zip", "7z", "tar"] }
        let defaults = UserDefaults.standard
        savedArguments = defaults.volatileDomain(forName: UserDefaults.argumentDomain)
        defaults.removeVolatileDomain(forName: UserDefaults.argumentDomain)
        defaults.setVolatileDomain(savedArguments.merging(["RarPath": rar.url.path]) { $1 }, forName: UserDefaults.argumentDomain)
        return ["zip", "7z", "tar", "rar"]
    }

    /// An archive of the tree: docs/a.txt, docs/sub/b.txt, top.txt and x/keep.txt, with their folders.
    private func archive(_ format: String, password: String? = nil, encryptNames: Bool = false) throws -> ArchiveInfo {
        let path = workspace.path("tree-\(UUID().uuidString.prefix(4)).\(format)")
        let items = ["docs", "top.txt", "x"].map { workspace.path("tree/\($0)") }
        if format == "rar" {
            let tool = try RarTool.locate()
            var args = ["a", "-r", "-idq", "-ep1"]
            if let password { args.append((encryptNames ? "-hp" : "-p") + password) }
            let result = try tool.run(args + [path] + items, in: workspace.path("tree"))
            XCTAssertEqual(result.status, 0, result.output)
        } else {
            var options = SevenZipBridge.UpdateOptions(format: format, password: password)
            options.encryptHeaders = encryptNames
            update(path, items, options)
        }
        return try listed(path, password: password)
    }

    private func listed(_ path: String, password: String? = nil) throws -> ArchiveInfo {
        guard case .ok(let info) = ArchiveReader.list(path, password: password) else { throw XCTSkip("\(path) did not list") }
        return info
    }

    /// The archive's names, folders without their trailing "/".
    private func names(_ path: String, password: String? = nil) -> Set<String> {
        Set(((try? listed(path, password: password))?.entries ?? []).map { $0.name.hasSuffix("/") ? String($0.name.dropLast()) : $0.name })
    }

    private func move(_ info: ArchiveInfo, _ names: [String], into folder: String, password: String? = nil) -> (ok: Bool, told: String) {
        var ok = false
        let request = Ops.Move(info: info, names: names, folder: folder)
        let told = printed { ok = finished { Ops.move(request, password: password, host: nil, completion: $0) } }
        return (ok, told)
    }

    func testItemsMoveIntoAFolderWithEverythingInThemInEveryFormat() throws {
        for format in formats() {
            let info = try archive(format)
            let moved = move(info, ["top.txt", "docs"], into: "x")
            XCTAssertTrue(moved.ok, "\(format): \(moved.told)")
            let expected: Set = ["x", "x/keep.txt", "x/top.txt", "x/docs", "x/docs/a.txt", "x/docs/sub", "x/docs/sub/b.txt"]
            XCTAssertEqual(names(info.path), expected, format)
            // And back to the top
            XCTAssertTrue(move(try listed(info.path), ["x/top.txt"], into: "").ok, format)
            XCTAssertTrue(names(info.path).contains("top.txt"), format)
            let out = try workspace.makeDirectory("out-\(format)")
            let whole = Ops.Extraction(info: try listed(info.path), names: nil, dest: out)
            XCTAssertTrue(finished { Ops.extract(whole, password: nil, host: nil, completion: $0) })
            XCTAssertEqual(workspace.contents("out-\(format)/x/docs/sub/b.txt"), Data("bb".utf8), format)
            XCTAssertEqual(workspace.contents("out-\(format)/top.txt"), Data("top".utf8), format)
        }
    }

    /// An item already in the folder stays as it is, and with nothing to move the archive is not written.
    func testItemsAlreadyThereAreLeftAlone() throws {
        let info = try archive("zip")
        let before = try FileManager.default.attributesOfItem(atPath: info.path)[.modificationDate] as? Date
        let moved = move(info, ["x/keep.txt"], into: "x")
        XCTAssertTrue(moved.ok, moved.told)
        XCTAssertEqual(try FileManager.default.attributesOfItem(atPath: info.path)[.modificationDate] as? Date, before)
    }

    func testAFolderNeverGoesIntoItself() throws {
        let info = try archive("7z")
        let before = names(info.path)
        for target in ["docs", "docs/sub"] {
            let moved = move(info, ["docs"], into: target)
            XCTAssertFalse(moved.ok, target)
            XCTAssertTrue(moved.told.contains(loc.t("move_into_itself", "docs")), moved.told)
        }
        XCTAssertEqual(names(info.path), before)
    }

    /// Two items that would get one path are refused: the engines would keep both, one hidden behind the other.
    func testTwoItemsOfOneNameAreRefused() throws {
        try Data("other a".utf8).write(to: workspace.url("tree/x/a.txt"))
        let info = try archive("zip")
        let before = names(info.path)
        let moved = move(info, ["docs/a.txt", "x/a.txt"], into: "")
        XCTAssertFalse(moved.ok)
        XCTAssertTrue(moved.told.contains(loc.t("move_same_name", "a.txt")), moved.told)
        XCTAssertEqual(names(info.path), before)
    }

    /// A name already in the folder asks Replace or Cancel. Cancel leaves the archive as it was; Replace puts the moved
    /// item in place of the one there, with one entry under the name, where the engines wrote two.
    func testANameTakenAsksReplaceOrCancel() throws {
        try Data("other".utf8).write(to: workspace.url("tree/x/top.txt"))
        let info = try archive("zip")
        let before = names(info.path)
        // An unseen screen answers with the last button, Cancel
        let screen = UnseenScreen()
        withPrompter(DebugPrompter(base: screen, environment: { [:] })) { XCTAssertFalse(move(info, ["top.txt"], into: "x").ok) }
        XCTAssertEqual(screen.reached, [.ask(Question(topic: .question, title: loc.t("move_replace_title", "top.txt", "x"),
                                                      message: loc.t("move_replace_message"),
                                                      buttons: [loc.t("overwrite_replace"), loc.t("cancel")]))])
        XCTAssertEqual(names(info.path), before)
        let replaced = move(info, ["top.txt"], into: "x")
        XCTAssertTrue(replaced.ok, replaced.told)
        XCTAssertTrue(replaced.told.contains(loc.t("move_replace_title", "top.txt", "x")), replaced.told)
        let after = try listed(info.path)
        XCTAssertEqual(after.entries.filter { $0.name == "x/top.txt" }.count, 1)
        XCTAssertFalse(names(info.path).contains("top.txt"))
        XCTAssertEqual(after.entries.first { $0.name == "x/top.txt" }?.size, 3, "the item there was kept, not the one moved")
        XCTAssertFalse(after.entries.contains { $0.name.contains(".replaced-") }, "the replaced item stayed, put aside")
    }

    /// Replace swaps in one write, the item there put aside and the moved one in its place, and deletes the item put
    /// aside after: when that fails, the moved item is in place, the replaced one is still in the archive under the
    /// name it was put aside as, and the user is told. Deleted first, as it once was, it was gone for good whenever
    /// the move after it failed.
    func testAReplacedItemIsKeptWhenItsRemovalFails() throws {
        try Data("other".utf8).write(to: workspace.url("tree/x/top.txt"))
        for format in formats() {
            let info = try archive(format)
            Ops.deleteReplaced = { _, _, password, _, completion in completion(false, password) }
            let moved = move(info, ["top.txt"], into: "x")
            XCTAssertTrue(moved.ok, "\(format): \(moved.told)")
            let after = try listed(info.path)
            XCTAssertEqual(after.entries.first { $0.name == "x/top.txt" }?.size, 3, "\(format): the moved item is not in place")
            let aside = try XCTUnwrap(after.entries.first { $0.name.hasPrefix("x/.top.txt.replaced-") }, format)
            XCTAssertEqual(aside.size, 5, "\(format): the replaced item is lost")
            XCTAssertTrue(moved.told.contains(loc.t("move_replaced_kept", aside.name)), moved.told)
            XCTAssertFalse(names(info.path).contains("top.txt"), format)
        }
    }

    /// A folder the archive's names imply, with no entry of its own, takes a name too: moving a file of that name there
    /// asks first.
    func testAFolderOnlyItsNamesImplyIsATakenName() throws {
        let zip = workspace.path("implied.zip")
        try HostileArchive.zip([.file("x/d/a.txt", "a"), .file("y/d", "file")]).write(to: URL(fileURLWithPath: zip))
        let info = try listed(zip)
        let screen = UnseenScreen()
        withPrompter(DebugPrompter(base: screen, environment: { [:] })) { XCTAssertFalse(move(info, ["y/d"], into: "x").ok) }
        XCTAssertEqual(screen.reached, [.ask(Question(topic: .question, title: loc.t("move_replace_title", "d", "x"),
                                                      message: loc.t("move_replace_message"),
                                                      buttons: [loc.t("overwrite_replace"), loc.t("cancel")]))])
    }

    /// An archive whose names are encrypted, moved with no password known, asks for it.
    func testAMissingPasswordIsAskedFor() throws {
        let info = try archive("7z", password: "pw", encryptNames: true)
        withEnvironment([.password: "pw"]) {
            let moved = move(info, ["top.txt"], into: "docs", password: nil)
            XCTAssertTrue(moved.ok, moved.told)
        }
        XCTAssertTrue(names(info.path, password: "pw").contains("docs/top.txt"))
    }

    func testVolumeSetsAndCompressedTarsTakeNoMoves() throws {
        var options = SevenZipBridge.UpdateOptions(format: "7z")
        options.volumeSize = 64
        update(workspace.path("parts.7z"), [workspace.path("tree/docs"), workspace.path("tree/x")], options)
        let parts = try listed(workspace.path("parts.7z.001"))
        let refused = move(parts, ["docs"], into: "x")
        XCTAssertFalse(refused.ok)
        XCTAssertTrue(refused.told.contains(loc.t("move_split_unsupported")), refused.told)
        let tar = workspace.path("t.tar")
        update(tar, [workspace.path("tree/docs"), workspace.path("tree/x")], SevenZipBridge.UpdateOptions(format: "tar"))
        update(workspace.path("t.tar.gz"), [tar], SevenZipBridge.UpdateOptions(format: "gzip"))
        let tgz = move(try listed(workspace.path("t.tar.gz")), ["docs"], into: "x")
        XCTAssertFalse(tgz.ok)
        XCTAssertTrue(tgz.told.contains(loc.t("move_tar_compressed_unsupported")), tgz.told)
    }

    func testRarIsNeverGivenANameItWouldReadAsAPattern() throws {
        guard formats().contains("rar") else { throw XCTSkip("no rar") }
        try Data("w".utf8).write(to: workspace.url("tree/x/w*.txt"))
        let info = try archive("rar")
        let before = names(info.path)
        let moved = move(info, ["x/w*.txt"], into: "docs")
        XCTAssertFalse(moved.ok)
        XCTAssertTrue(moved.told.contains(loc.t("rar_wildcard_move", "w*.txt")), moved.told)
        XCTAssertEqual(names(info.path), before)
    }

    /// An archive whose names are encrypted moves with its password, and keeps them encrypted.
    func testAnArchiveWithEncryptedNamesMovesWithItsPassword() throws {
        for format in formats().filter({ $0 == "7z" || $0 == "rar" }) {
            let info = try archive(format, password: "pw", encryptNames: true)
            XCTAssertTrue(info.headersEncrypted, format)
            let moved = move(info, ["top.txt"], into: "docs", password: "pw")
            XCTAssertTrue(moved.ok, "\(format): \(moved.told)")
            XCTAssertTrue(names(info.path, password: "pw").contains("docs/top.txt"), format)
            guard case .ok(let locked) = ArchiveReader.list(info.path, password: nil) else { continue }
            XCTAssertTrue(locked.entries.isEmpty, "\(format): the names came out readable")
        }
    }

    /// rar answers "Done" and renames nothing for a name the archive no longer holds, as when it changed after it
    /// was listed: the archive is listed again, and a move the engine did not make is reported. An archive whose names
    /// are encrypted, given no password, fails as rar asks for one.
    func testAMoveTheEngineDidNotMakeIsReported() throws {
        guard formats().contains("rar") else { throw XCTSkip("no rar") }
        let info = try archive("rar")
        var stale = info
        stale.entries.append(ArchiveEntry(name: "gone.txt", isDirectory: false))
        let moved = move(stale, ["gone.txt"], into: "x")
        XCTAssertFalse(moved.ok, moved.told)
        XCTAssertTrue(moved.told.contains(loc.t("move_not_done")), moved.told)

        var locked = try archive("rar", password: "pw", encryptNames: true)
        locked.headersEncrypted = false
        let unlocked = move(locked, ["top.txt"], into: "docs", password: nil)
        XCTAssertFalse(unlocked.ok, unlocked.told)
        XCTAssertTrue(unlocked.told.contains(loc.t("move_failed_title")), unlocked.told)
    }

    /// With less free space than the archive takes, nothing is written and the user is told.
    func testTooLittleFreeSpaceRefusesBeforeWriting() throws {
        let info = try archive("zip")
        let before = names(info.path)
        // The app's own reads the volume the archive is on
        XCTAssertGreaterThan(savedFreeBytes(workspace.root.path) ?? 0, 0)
        Ops.freeBytes = { _ in 10 }
        let moved = move(info, ["top.txt"], into: "x")
        XCTAssertFalse(moved.ok)
        XCTAssertTrue(moved.told.contains(loc.t("move_failed_title")), moved.told)
        XCTAssertEqual(names(info.path), before)
    }
}
