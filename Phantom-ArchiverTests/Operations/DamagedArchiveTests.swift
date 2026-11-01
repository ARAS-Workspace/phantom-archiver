import XCTest
@testable import PhantomArchiver

/// Encrypted archives damaged after they were written, which 7-Zip reports as a wrong password: a password the archive
/// has accepted is not asked for again, nor one the user has just typed twice, and the damage is told in 7-Zip's own
/// lines. A password counts as accepted once the archive, its names locked, has listed with it, or once the check on
/// one of its files has gone through. The same password was asked for again and again, and cancelling said nothing.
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

    private func extract(_ info: ArchiveInfo, accepted: Bool, answering answers: Answers) throws -> Bool {
        let destination = try workspace.makeDirectory("out-\(UUID().uuidString)")
        var ok = true
        withPrompter(answers) {
            ok = finished {
                Ops.extract(.init(info: info, names: nil, dest: destination), password: "pw", accepted: accepted, host: nil, completion: $0)
            }
        }
        return ok
    }

    private func assertToldOnce(_ answers: Answers, _ title: String, asked: Int, _ context: String) {
        XCTAssertEqual(answers.asked, asked, "\(context): the password questions")
        XCTAssertEqual(answers.reports.map(\.title), [loc.t(title)], context)
        XCTAssertTrue(answers.reports.first?.detail.contains("big.bin") == true, "\(context): \(answers.reports)")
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
