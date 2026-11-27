import XCTest
@testable import PhantomArchiver

/// Encrypted archives damaged after they were written, which 7-Zip reports as a wrong password: a password the archive
/// has accepted is not asked for again, nor one the user has just typed twice, and the damage is told in 7-Zip's own
/// lines. A password counts as accepted once the archive, its names locked, has listed with it, or once the check on
/// one of its files has gone through. The same password was asked for again and again, and cancelling said nothing.
/// The check on one file, which Extract runs on a password not yet accepted, takes a file being extracted, and a
/// damaged file shows which one it took.
@MainActor
final class DamagedArchiveTests: XCTestCase {
    private var workspace: Workspace!

    override func setUpWithError() throws {
        workspace = try Workspace()
        setDebugAnswers()
    }

    override func tearDown() {
        clearDebugAnswers()
        workspace = nil
    }

    /// Answers each password question with `answer`, three times at most, and keeps what the app reports.
    private final class Answers: Prompter {
        let answer: String?
        private(set) var asked = 0
        private(set) var reports: [Report] = []
        private let screen = UnseenScreen()

        init(_ answer: String?) { self.answer = answer }

        func ask(_ question: Question) -> Answer { screen.ask(question) }
        func report(_ report: Report) { reports.append(report) }
        func askPassword(archiveName: String, wrong: Bool) -> String? {
            asked += 1
            return asked > 3 ? nil : answer
        }
        func askOverwrite(existing: [String], dest: String) -> Dialogs.OverwriteMode { screen.askOverwrite(existing: existing, dest: dest) }
        func choose(_ panel: Panel) -> [URL] { screen.choose(panel) }
        func open(_ url: URL) { screen.open(url) }
        func createArchive(_ form: CompressFormModel, on host: NSWindow?, completion: @escaping (CompressOptions?) -> Void) {
            screen.createArchive(form, on: host, completion: completion)
        }
    }

    /// small.txt and big.bin (incompressible) locked with "pw", each in a block of its own, with one byte of big.bin's
    /// packed data changed: the small file still comes out, the big one fails its check. `alone` leaves small.txt out.
    private func damaged(_ name: String, format: String, namesToo: Bool = false, alone: Bool = false) throws -> ArchiveInfo {
        let folder = try workspace.makeDirectory("src-\(name)")
        try Data("small\n".utf8).write(to: URL(fileURLWithPath: "\(folder)/small.txt"))
        var big = Data(count: 256 * 1024)
        XCTAssertEqual(big.withUnsafeMutableBytes { SecRandomCopyBytes(kSecRandomDefault, $0.count, $0.baseAddress!) }, errSecSuccess)
        try big.write(to: URL(fileURLWithPath: "\(folder)/big.bin"))
        var options = SevenZipBridge.CreateOptions(format: format, solid: format == "7z" ? 0 : -1, password: "pw")
        options.encryptHeaders = namesToo
        let archive = workspace.path(name)
        create(archive, (alone ? [] : ["\(folder)/small.txt"]) + ["\(folder)/big.bin"], options)
        var bytes = try Data(contentsOf: URL(fileURLWithPath: archive))
        bytes[bytes.count / 2] ^= 0xFF
        try bytes.write(to: URL(fileURLWithPath: archive))
        XCTAssertEqual(run(.test(archive: archive, password: "pw")).code, .wrongPassword, "\(name) does not read as a wrong password")
        guard case .ok(let info) = ArchiveReader.list(archive, password: "pw") else { throw XCTSkip("\(name) did not list") }
        return info
    }

    private func test(_ info: ArchiveInfo, accepted: Bool, answering answers: Answers) -> Bool {
        var ok = true
        withPrompter(answers) { ok = finished { Ops.test(info: info, password: "pw", accepted: accepted, host: nil, completion: $0) } }
        return ok
    }

    private func extract(_ info: ArchiveInfo, names: [String]? = nil, accepted: Bool, answering answers: Answers) throws -> Bool {
        let extraction = Ops.Extraction(info: info, names: names, dest: try workspace.makeDirectory("out-\(UUID().uuidString)"))
        var ok = true
        withPrompter(answers) {
            ok = finished { Ops.extract(extraction, password: "pw", accepted: accepted, host: nil, completion: $0) }
        }
        return ok
    }

    private func assertToldOnce(_ answers: Answers, _ title: String, asked: Int, file: String = "big.bin", _ context: String) {
        XCTAssertEqual(answers.asked, asked, "\(context): the password questions")
        XCTAssertEqual(answers.reports.map(\.title), [loc.t(title)], context)
        XCTAssertTrue(answers.reports.first?.detail.contains(file) == true, "\(context): \(answers.reports)")
    }

    private func random(_ count: Int) -> Data {
        var data = Data(count: count)
        XCTAssertEqual(data.withUnsafeMutableBytes { SecRandomCopyBytes(kSecRandomDefault, $0.count, $0.baseAddress!) }, errSecSuccess)
        return data
    }

    /// `files` (name, contents) locked with "pw" in `format`, then `damage` applied to its bytes; `checking` names a file
    /// that fails and one that comes out, which the archive is checked for.
    private func locked(_ name: String, format: String, solid: Int32 = -1, files: [(String, Data)],
                        checking: (damaged: String, intact: String), damage: (inout Data) -> Void) throws -> ArchiveInfo {
        let folder = try workspace.makeDirectory("src-\(name)")
        for (file, contents) in files { try contents.write(to: URL(fileURLWithPath: "\(folder)/\(file)")) }
        let archive = workspace.path(name)
        create(archive, files.map { "\(folder)/\($0.0)" }, SevenZipBridge.CreateOptions(format: format, solid: solid, password: "pw"))
        var bytes = try Data(contentsOf: URL(fileURLWithPath: archive))
        damage(&bytes)
        try bytes.write(to: URL(fileURLWithPath: archive))
        for (file, code) in [(checking.damaged, SevenZipBridge.Code.wrongPassword), (checking.intact, .ok)] {
            let out = try workspace.makeDirectory("probe-\(UUID().uuidString)")
            let outcome = run(.extract(archive: archive, destination: out, items: [file], overwrite: .overwrite, password: "pw"))
            XCTAssertEqual(outcome.code, code, "\(name): \(file)")
        }
        guard case .ok(let info) = ArchiveReader.list(archive, password: "pw") else { throw XCTSkip("\(name) did not list") }
        return info
    }

    /// A ZIP of small.txt (the smaller, first) and big.bin, with a byte of small.txt's encrypted data changed.
    private func zipDamagingTheSmallFile() throws -> ArchiveInfo {
        try locked("small-damaged.zip", format: "zip", files: [("small.txt", random(4096)), ("big.bin", random(64 * 1024))],
                   checking: ("small.txt", "big.bin")) { bytes in
            let header = Data("PK\u{3}\u{4}".utf8)
            var at = bytes.startIndex
            while let found = bytes.range(of: header, in: at..<bytes.endIndex) {
                let start = found.lowerBound
                let nameLength = Int(bytes[start + 26]) | Int(bytes[start + 27]) << 8
                let extraLength = Int(bytes[start + 28]) | Int(bytes[start + 29]) << 8
                if bytes[(start + 30)..<(start + 30 + nameLength)] == Data("small.txt".utf8) {
                    bytes[start + 30 + nameLength + extraLength + 100] ^= 0xFF
                    return
                }
                at = found.upperBound
            }
            XCTFail("small.txt's header was not found")
        }
    }

    /// A solid 7z of a-first.bin and z-small.bin, the smaller, last in the block, with a byte of the block changed a
    /// thousand bytes before the header (which 7-Zip packs right behind the block): the first file still comes out, the
    /// last fails.
    private func solidDamagingTheLastFile() throws -> ArchiveInfo {
        let files = [("a-first.bin", random(64 * 1024)), ("z-small.bin", random(2048))]
        return try locked("solid.7z", format: "7z", solid: 1, files: files, checking: ("z-small.bin", "a-first.bin")) { bytes in
            let next = (0..<8).reduce(0) { $0 | Int(bytes[bytes.startIndex + 12 + $1]) << (8 * $1) }
            bytes[bytes.startIndex + 32 + next - 1000] ^= 0xFF
        }
    }

    /// A password the archive has accepted is not asked for when an item then fails: the window's, whose archive listed
    /// with it, or one the check on small.txt has just accepted. Test and Extract say what 7-Zip found, at once.
    func testAnAcceptedPasswordIsNotAskedForAgain() throws {
        let locked = try damaged("names.7z", format: "7z", namesToo: true)
        var answers = Answers(nil)
        XCTAssertFalse(test(locked, accepted: true, answering: answers))
        assertToldOnce(answers, "test_failed_title", asked: 0, "Test, names locked")
        answers = Answers(nil)
        XCTAssertFalse(try extract(locked, accepted: true, answering: answers))
        assertToldOnce(answers, "extract_failed_title", asked: 0, "Extract, names locked")

        for (name, format) in [("plain.7z", "7z"), ("plain.zip", "zip")] {
            let plain = try damaged(name, format: format)
            answers = Answers(nil)
            XCTAssertFalse(try extract(plain, accepted: false, answering: answers))
            assertToldOnce(answers, "extract_failed_title", asked: 0, "Extract, \(name)")
        }
    }

    /// A password not yet accepted is asked for once more, marked wrong; the same one typed again is taken as damage and
    /// told, not asked for a third time: in Test, in Extract, and in the check Extract runs first when the file it
    /// checks on is the damaged one. An accepted flag with no password covers nothing: the password the operation asks
    /// for itself is checked as any other.
    func testThePasswordTypedTwiceIsTakenAsDamage() throws {
        for (name, format) in [("plain.7z", "7z"), ("plain.zip", "zip")] {
            let plain = try damaged(name, format: format)
            let answers = Answers("pw")
            XCTAssertFalse(test(plain, accepted: false, answering: answers))
            assertToldOnce(answers, "test_failed_title", asked: 1, "Test, \(name)")
        }
        let locked = try damaged("names.7z", format: "7z", namesToo: true)
        var answers = Answers("pw")
        XCTAssertFalse(try extract(locked, accepted: false, answering: answers))
        assertToldOnce(answers, "extract_failed_title", asked: 1, "Extract, names locked")
        let alone = try damaged("alone.zip", format: "zip", alone: true)
        answers = Answers("pw")
        XCTAssertFalse(try extract(alone, accepted: false, answering: answers))
        assertToldOnce(answers, "extract_failed_title", asked: 1, "the check, on the damaged file")

        let plain = try damaged("unasked.7z", format: "7z")
        answers = Answers("pw")
        withPrompter(answers) {
            XCTAssertFalse(finished { Ops.test(info: plain, password: nil, accepted: true, host: nil, completion: $0) })
        }
        assertToldOnce(answers, "test_failed_title", asked: 2, "Test, the password it asked for")
        answers = Answers("pw")
        let destination = try workspace.makeDirectory("unasked-out")
        withPrompter(answers) {
            XCTAssertFalse(finished {
                Ops.extract(.init(info: locked, names: nil, dest: destination), password: nil, accepted: true, host: nil, completion: $0)
            })
        }
        assertToldOnce(answers, "extract_failed_title", asked: 2, "Extract, the password it asked for")
    }

    /// A password already accepted goes straight to the extraction, without the check on one of its files: here the
    /// file the check takes is damaged, so a check would have refused the password and asked again.
    func testAnAcceptedPasswordIsNotCheckedAgain() throws {
        let zip = try zipDamagingTheSmallFile()
        let answers = Answers(nil)
        XCTAssertFalse(try extract(zip, accepted: true, answering: answers))
        assertToldOnce(answers, "extract_failed_title", asked: 0, file: "small.txt", "an accepted password")
    }

    /// The check takes one of the files being extracted: the selection's own, whatever the archive's smallest is, and in
    /// a solid archive the first of them, which 7-Zip reaches without decoding the rest, also once a wrong password has
    /// been refused. It took the archive's smallest file, here damaged, and asked again for the right password.
    func testTheCheckTakesAFileBeingExtracted() throws {
        let zip = try zipDamagingTheSmallFile()
        var answers = Answers(nil)
        XCTAssertTrue(try extract(zip, names: ["big.bin"], accepted: false, answering: answers), "the selection")
        XCTAssertEqual(answers.asked, 0, "the selection")
        XCTAssertEqual(answers.reports, [], "the selection")
        answers = Answers("pw")
        let afterWrong = Ops.Extraction(info: zip, names: ["big.bin"], dest: try workspace.makeDirectory("after-wrong"))
        withPrompter(answers) { XCTAssertTrue(finished { Ops.extract(afterWrong, password: "nope", host: nil, completion: $0) }) }
        XCTAssertEqual(answers.asked, 1, "the selection, after a wrong password")

        let solid = try solidDamagingTheLastFile()
        XCTAssertTrue(solid.solid)
        answers = Answers(nil)
        XCTAssertFalse(try extract(solid, accepted: false, answering: answers))
        assertToldOnce(answers, "extract_failed_title", asked: 0, file: "z-small.bin", "a solid archive")
    }

    /// An archive without a password whose damaged file is named like a password problem is told as damaged, without a
    /// password question: whether a password was wrong is 7-Zip's code alone, never the words of its lines, which name
    /// the files. A damaged "Wrong password.txt" in a ZIP without a password asked for one, and cancelling said nothing.
    func testADamagedFileNamedLikeAPasswordProblemAsksNoPassword() throws {
        let folder = try workspace.makeDirectory("src-named")
        try random(256 * 1024).write(to: URL(fileURLWithPath: "\(folder)/Wrong password.txt"))
        let archive = workspace.path("named.zip")
        create(archive, ["\(folder)/Wrong password.txt"], SevenZipBridge.CreateOptions(format: "zip"))
        var bytes = try Data(contentsOf: URL(fileURLWithPath: archive))
        bytes[bytes.count / 2] ^= 0xFF
        try bytes.write(to: URL(fileURLWithPath: archive))
        XCTAssertEqual(run(.test(archive: archive, password: nil)).code, .dataError)
        guard case .ok(let info) = ArchiveReader.list(archive, password: nil) else { return XCTFail("\(archive) did not list") }

        var answers = Answers(nil)
        withPrompter(answers) { XCTAssertFalse(finished { Ops.test(info: info, password: nil, host: nil, completion: $0) }) }
        assertToldOnce(answers, "test_failed_title", asked: 0, file: "Wrong password.txt", "Test")
        answers = Answers(nil)
        XCTAssertFalse(try extract(info, accepted: false, answering: answers))
        assertToldOnce(answers, "extract_failed_title", asked: 0, file: "Wrong password.txt", "Extract")
    }

    /// The window hands on what its password has done: once its archive, names locked, has listed with it, Test says
    /// what 7-Zip found without asking.
    func testTheWindowHandsOnItsAcceptedPassword() throws {
        let locked = try damaged("names.7z", format: "7z", namesToo: true)
        let window = ArchiveWindow.make()
        window.show()
        addTeardownBlock { window.close() }
        withEnvironment([.password: "pw"]) { window.open(locked.path) }
        XCTAssertTrue(window.model.passwordAccepted)
        let answers = Answers(nil)
        withPrompter(answers) {
            window.perform(.testArchive)
            XCTAssertTrue(Hosting.eventually(within: 30) { !answers.reports.isEmpty })
        }
        assertToldOnce(answers, "test_failed_title", asked: 0, "the window's Test")
    }
}
