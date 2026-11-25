import XCTest
@testable import PhantomArchiver

/// Installing the RAR tool the user chose, into a scratch folder and never the app's own: RARLAB's tar.gz, its rar
/// folder and its program are taken with the download quarantine removed; anything else is refused before its
/// quarantine comes off, and the tool already installed stays.
final class RarInstallTests: XCTestCase {
    private var rar: RarTool!
    private var workspace: Workspace!
    private var target: String { workspace.path("installed") }
    private var installed: URL { URL(fileURLWithPath: target).appendingPathComponent("rar") }

    override func setUpWithError() throws {
        rar = try RarTool.locate()
        workspace = try Workspace()
    }

    override func tearDown() {
        workspace = nil
    }

    /// The version `rar` reports, nil when it answers otherwise or does not run.
    private func reportedVersion(of rar: URL) -> String? {
        guard case .version(let version) = RarTools.versionAnswer(of: rar) else { return nil }
        return version
    }

    private func quarantine(_ path: String) {
        let value = Data("0083;00000000;Safari;".utf8)
        _ = value.withUnsafeBytes { setxattr(path, "com.apple.quarantine", $0.baseAddress, value.count, 0, XATTR_NOFOLLOW) }
    }

    /// RARLAB's download as a browser leaves it: the rar folder in a quarantined tar.gz.
    private func download() throws -> URL {
        let folder = rar.url.deletingLastPathComponent()
        let tarball = workspace.url("rarmacos.tar.gz")
        let tar = Process()
        tar.executableURL = URL(fileURLWithPath: "/usr/bin/tar")
        tar.arguments = ["-czf", tarball.path, "-C", folder.deletingLastPathComponent().path, folder.lastPathComponent]
        try tar.run()
        tar.waitUntilExit()
        XCTAssertEqual(tar.terminationStatus, 0)
        quarantine(tarball.path)
        return tarball
    }

    /// Another program under the name rar, quarantined like a download.
    private func impostor(_ name: String, copying program: String) throws -> URL {
        let folder = try workspace.makeDirectory(name)
        let path = (folder as NSString).appendingPathComponent("rar")
        try FileManager.default.copyItem(atPath: program, toPath: path)
        quarantine(path)
        return URL(fileURLWithPath: path)
    }

    /// A program that answers -iver with `answer`, as RARLAB's rar answers it ("7.23", or "7.30 beta 1" for a beta).
    private func answering(_ answer: String) throws -> URL {
        let path = workspace.path("answers-\(UUID().uuidString)")
        try "#!/bin/sh\nprintf '%s\\n' '\(answer)'\n".write(toFile: path, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: path)
        return URL(fileURLWithPath: path)
    }

    /// RARLAB's rar, quarantined like a download, whose version answer is written "7-23": it passes the light check
    /// and runs, but does not answer as rar does. Signed again, ad hoc, as its signature no longer matches.
    private func answeringOtherwise() throws -> URL {
        let copy = try impostor("otherwise", copying: rar.url.path)
        var program = try Data(contentsOf: copy)
        let format = try XCTUnwrap("%d.%02d".data(using: .utf32LittleEndian))
        let changed = try XCTUnwrap("%d-%02d".data(using: .utf32LittleEndian))
        let range = try XCTUnwrap(program.range(of: format), "rar's version format")
        program.replaceSubrange(range, with: changed)
        try program.write(to: copy)
        let sign = Process()
        sign.executableURL = URL(fileURLWithPath: "/usr/bin/codesign")
        sign.arguments = ["--sign", "-", "--force", copy.path]
        sign.standardOutput = FileHandle.nullDevice; sign.standardError = FileHandle.nullDevice
        try sign.run()
        sign.waitUntilExit()
        XCTAssertEqual(sign.terminationStatus, 0)
        quarantine(copy.path)
        return copy
    }

    private func assertRefused(_ source: URL, _ key: String, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertThrowsError(try RarTools.install(from: source, into: target), file: file, line: line) { error in
            XCTAssertEqual((error as? RarTools.InstallError)?.message, loc.t(key), file: file, line: line)
        }
    }

    func testRarlabsDownloadIsInstalledWithoutItsQuarantine() throws {
        try RarTools.install(from: try download(), into: target)
        XCTAssertEqual(reportedVersion(of: installed), reportedVersion(of: rar.url))
        XCTAssertNil(Quarantine.value(of: installed.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: "\(target)/default.sfx"))
    }

    /// The whole way through the app's questions: PHANTOM_ARCHIVER_DEBUG_RARTOOL chooses the tool already downloaded,
    /// and PHANTOM_ARCHIVER_DEBUG_CHOOSE gives the panel RARLAB's tar.gz; the tool is installed where the questions are
    /// told to.
    func testTheToolChosenThroughTheQuestionsIsInstalled() throws {
        let tarball = try download()
        setDebugAnswers()
        defer { clearDebugAnswers() }
        withEnvironment([.rarTool: "choose", .choose: tarball.path]) {
            _ = printed { XCTAssertTrue(RarTools.askForTool(into: target)) }
        }
        XCTAssertEqual(reportedVersion(of: installed), reportedVersion(of: rar.url))
    }

    func testTheRarFolderAndTheProgramAreTakenToo() throws {
        try RarTools.install(from: rar.url.deletingLastPathComponent(), into: target)
        XCTAssertNotNil(reportedVersion(of: installed))
        try RarTools.install(from: rar.url, into: target)
        XCTAssertNotNil(reportedVersion(of: installed))
    }

    /// A folder whose rar and default.sfx are symbolic links to RARLAB's files elsewhere, absolute or relative, as a
    /// folder of the user's own programs holds them: what is installed is the files themselves, and the files the links
    /// point at keep their quarantine and mode. The links were copied as links, so that the tool installed pointed out
    /// of its folder at a file never checked again, its quarantine and mode were changed there, and a relative link
    /// pointed at nothing.
    func testLinksAreInstalledAsTheFilesTheyPointAt() throws {
        let real = try impostor("real", copying: rar.url.path)
        let sfx = real.deletingLastPathComponent().appendingPathComponent("default.sfx")
        try FileManager.default.copyItem(at: rar.url.deletingLastPathComponent().appendingPathComponent("default.sfx"), to: sfx)
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: real.path)
        for (name, prefix) in [("absolute", real.deletingLastPathComponent().path), ("relative", "../real")] {
            let folder = try workspace.makeDirectory(name)
            for file in ["rar", "default.sfx"] {
                try FileManager.default.createSymbolicLink(atPath: "\(folder)/\(file)", withDestinationPath: "\(prefix)/\(file)")
            }
            try RarTools.install(from: URL(fileURLWithPath: folder), into: target)
            for file in ["rar", "default.sfx"] {
                let kind = try FileManager.default.attributesOfItem(atPath: "\(target)/\(file)")[.type] as? FileAttributeType
                XCTAssertEqual(kind, .typeRegular, "\(name) \(file)")
            }
            XCTAssertEqual(reportedVersion(of: installed), reportedVersion(of: rar.url), name)
            XCTAssertNil(Quarantine.value(of: installed.path), name)
        }
        XCTAssertNotNil(Quarantine.value(of: real.path), "the file a link points at lost its quarantine")
        XCTAssertEqual(try FileManager.default.attributesOfItem(atPath: real.path)[.posixPermissions] as? Int, 0o700)
    }

    /// The light check: a Mach-O program carrying RARLAB's copyright. The tool cannot be run to ask it before its
    /// quarantine comes off, so an impostor is refused unrun, a script never gets to write its marker.
    func testAnotherProgramNamedRarIsRefusedUnrun() throws {
        XCTAssertTrue(RarTools.looksLikeRarlabRar(at: rar.url.path))
        assertRefused(try impostor("echo", copying: "/bin/echo"), "rar_tool_err_not_rarlab")

        let marker = workspace.path("ran")
        let script = workspace.path("script.sh")
        try "#!/bin/sh\ntouch '\(marker)'\necho 7.23\n".write(toFile: script, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: script)
        assertRefused(try impostor("script", copying: script), "rar_tool_err_not_rarlab")
        XCTAssertFalse(FileManager.default.fileExists(atPath: marker), "the impostor ran")
        XCTAssertFalse(FileManager.default.fileExists(atPath: target))
    }

    /// A RARLAB build that does not run here (another architecture, a damaged download) passes the light check and
    /// fails when the staged copy is asked its version; the tool already installed is only replaced after that.
    func testAFailedInstallKeepsTheToolAlreadyThere() throws {
        try RarTools.install(from: rar.url.deletingLastPathComponent(), into: target)
        let broken = try impostor("broken", copying: rar.url.path)
        let handle = try FileHandle(forWritingTo: broken)
        try handle.seek(toOffset: 16)
        try handle.write(contentsOf: Data(count: 4096))
        try handle.close()
        XCTAssertTrue(RarTools.looksLikeRarlabRar(at: broken.path))
        assertRefused(broken, "rar_tool_err_wrong_arch")
        XCTAssertNotNil(reportedVersion(of: installed), "the installed tool is gone")
        let leftovers = try FileManager.default.contentsOfDirectory(atPath: workspace.root.path).filter { $0.contains(".installing-") }
        XCTAssertEqual(leftovers, [])
    }

    /// A beta of rar answers -iver with its beta number, "7.30 beta 1", and was refused as a build for another Mac.
    func testABetaIsTakenAtTheVersionItReports() throws {
        XCTAssertEqual(reportedVersion(of: try answering("7.30 beta 1")), "7.30 beta 1")
        XCTAssertEqual(reportedVersion(of: try answering("7.23")), "7.23")
        XCTAssertNil(reportedVersion(of: try answering("7.30 beta")))
        XCTAssertNil(reportedVersion(of: try answering("RAR 7.23")))
    }

    /// Why a tool gave no version: it did not start, or the system stopped it, as a build for another processor or a
    /// damaged one (the architecture message); or it ran and failed or answered something else (a message of its own).
    func testTheVersionAnswerSaysWhetherTheToolRan() throws {
        XCTAssertEqual(RarTools.versionAnswer(of: try answering("7.30 beta 1")), .version("7.30 beta 1"))
        XCTAssertEqual(RarTools.versionAnswer(of: try answering("7.23")), .version("7.23"))
        XCTAssertEqual(RarTools.versionAnswer(of: try answering("hello")), .other)
        let failing = workspace.path("failing")
        try "#!/bin/sh\necho 7.23\nexit 1\n".write(toFile: failing, atomically: true, encoding: .utf8)
        let stopped = workspace.path("stopped")
        try "#!/bin/sh\necho 7.23\nkill -KILL $$\n".write(toFile: stopped, atomically: true, encoding: .utf8)
        for path in [failing, stopped] { try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: path) }
        XCTAssertEqual(RarTools.versionAnswer(of: URL(fileURLWithPath: failing)), .other)
        XCTAssertEqual(RarTools.versionAnswer(of: URL(fileURLWithPath: stopped)), .didNotRun)
        XCTAssertEqual(RarTools.versionAnswer(of: URL(fileURLWithPath: workspace.path("missing"))), .didNotRun)
    }

    /// A RARLAB build that runs but does not answer -iver as rar does is refused with a message of its own: it was
    /// told to fetch the build for its processor, which it had.
    func testAToolThatRunsButAnswersOtherwiseIsToldSo() throws {
        try RarTools.install(from: rar.url.deletingLastPathComponent(), into: target)
        let otherwise = try answeringOtherwise()
        XCTAssertTrue(RarTools.looksLikeRarlabRar(at: otherwise.path))
        assertRefused(otherwise, "rar_tool_err_no_version")
        XCTAssertEqual(reportedVersion(of: installed), reportedVersion(of: rar.url), "the installed tool is gone")
    }

    func testAFolderWithoutRarIsRefused() throws {
        assertRefused(URL(fileURLWithPath: try workspace.makeDirectory("empty")), "rar_tool_err_not_found")
    }

    /// The tool in use is the app's own when it is the copy in the app's folder or the one RarPath names, the system's
    /// anywhere else, and missing when there is none or it does not run (it prints no version). A tool that did not run
    /// read as missing while Settings' button tried to remove it.
    func testAToolIsMissingOwnOrTheSystems() {
        let own = ["/app/rar/rar", "/chosen/rar"]
        XCTAssertEqual(RarTools.classify(nil, version: nil, own: own), .missing)
        XCTAssertEqual(RarTools.classify(URL(fileURLWithPath: "/usr/local/bin/rar"), version: nil, own: own), .missing)
        XCTAssertEqual(RarTools.classify(URL(fileURLWithPath: "/app/rar/rar"), version: "RAR 7.23", own: own), .own(version: "RAR 7.23"))
        XCTAssertEqual(RarTools.classify(URL(fileURLWithPath: "/chosen/rar"), version: "RAR 7.23", own: own), .own(version: "RAR 7.23"))
        XCTAssertEqual(RarTools.classify(URL(fileURLWithPath: "/opt/homebrew/bin/rar"), version: "RAR 7.23", own: own),
                       .system(version: "RAR 7.23", path: "/opt/homebrew/bin/rar"))
    }

    /// The tool RarPath names (here the fetched one, in the argument domain and never saved) is the app's own, with the
    /// version it reports.
    func testTheToolRarPathNamesIsTheAppsOwn() throws {
        let defaults = UserDefaults.standard
        let saved = defaults.volatileDomain(forName: UserDefaults.argumentDomain)
        defaults.setVolatileDomain(saved.merging(["RarPath": rar.url.path]) { $1 }, forName: UserDefaults.argumentDomain)
        defer { defaults.setVolatileDomain(saved, forName: UserDefaults.argumentDomain) }
        let version = try XCTUnwrap(RarTools.version)
        XCTAssertEqual(RarTools.tool, .own(version: version))
    }
}
