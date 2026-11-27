import XCTest
@testable import PhantomArchiver

final class SevenZipBridgeTests: XCTestCase {
    private var workspace: Workspace!

    override func setUpWithError() throws {
        workspace = try Workspace()
    }

    override func tearDown() {
        workspace = nil
    }

    /// The vendored library is the release SOURCE names: its version, with the fork's suffix, is the release's tag.
    func testTheLibraryIsTheReleaseSourceNames() throws {
        let source = try String(contentsOf: Repository.root.appendingPathComponent("Libraries/SevenZipKit/SOURCE"), encoding: .utf8)
        let release = try XCTUnwrap(source.split(separator: "\n").first { $0.hasPrefix("Release:") })
        XCTAssertEqual(release.split(separator: "/").last?.removingPercentEncoding, "mac-v" + String(cString: sevenzip_get_version()))
    }

    func testSevenZipRoundTrip() throws {
        let archive = workspace.path("plain.7z")
        create(archive, workspace.sources, SevenZipBridge.CreateOptions(format: "7z", level: 5, solid: 1))

        let listing = try SevenZipBridge.list(archive, password: nil).get()
        XCTAssertEqual(listing.type, "7z")
        XCTAssertTrue(listing.solid)
        XCTAssertFalse(listing.headersEncrypted)
        XCTAssertEqual(Set(listing.items.map(\.path)), ["a.txt", "sub", "sub/b.bin", "sub/çalışma ğüş.txt"])
        XCTAssertFalse(try XCTUnwrap(listing.items.first { $0.path == "sub/b.bin" }).method.isEmpty, "no method")

        let destination = try workspace.makeDirectory("out")
        let extract = run(.extract(archive: archive, destination: destination, items: nil, overwrite: .overwrite, password: nil))
        XCTAssertEqual(extract.code, .ok, extract.error)
        XCTAssertEqual(workspace.contents("out/sub/b.bin"), workspace.contents("src/sub/b.bin"))
        XCTAssertEqual(workspace.contents("out/sub/çalışma ğüş.txt"), workspace.contents("src/sub/çalışma ğüş.txt"))

        XCTAssertEqual(run(.test(archive: archive, password: nil)).code, .ok)
    }

    func testSelectedItemsOnly() throws {
        let archive = workspace.path("plain.7z")
        create(archive, workspace.sources, SevenZipBridge.CreateOptions(format: "7z"))
        let destination = try workspace.makeDirectory("selected")
        let outcome = run(.extract(archive: archive, destination: destination, items: ["sub"], overwrite: .overwrite, password: nil))
        XCTAssertEqual(outcome.code, .ok, outcome.error)
        XCTAssertTrue(workspace.exists("selected/sub/b.bin"))
        XCTAssertFalse(workspace.exists("selected/a.txt"))
    }

    func testOverwritePolicies() throws {
        let archive = workspace.path("plain.7z")
        create(archive, workspace.sources, SevenZipBridge.CreateOptions(format: "7z"))
        let destination = try workspace.makeDirectory("out")
        try Data("changed".utf8).write(to: workspace.url("out/a.txt"))

        func extract(_ overwrite: SevenZipBridge.Overwrite) -> SevenZipBridge.Code {
            run(.extract(archive: archive, destination: destination, items: ["a.txt"], overwrite: overwrite, password: nil)).code
        }

        XCTAssertEqual(extract(.skip), .ok)
        XCTAssertEqual(workspace.contents("out/a.txt"), Data("changed".utf8))

        XCTAssertEqual(extract(.rename), .ok)
        XCTAssertTrue(workspace.exists("out/a_1.txt"))

        XCTAssertEqual(extract(.overwrite), .ok)
        XCTAssertEqual(workspace.contents("out/a.txt"), workspace.contents("src/a.txt"))
    }

    func testEncryptedHeadersNeedTheRightPassword() throws {
        let archive = workspace.path("secret.7z")
        var options = SevenZipBridge.CreateOptions(format: "7z", password: "sır-parola")
        options.encryptHeaders = true
        create(archive, workspace.sources, options)

        if case .failure(let failure) = SevenZipBridge.list(archive, password: nil) {
            XCTAssertEqual(failure.code, .passwordRequired)
        } else {
            XCTFail("listing without a password succeeded")
        }
        if case .failure(let failure) = SevenZipBridge.list(archive, password: "wrong") {
            XCTAssertEqual(failure.code, .wrongPassword)
        } else {
            XCTFail("listing with a wrong password succeeded")
        }
        let listing = try SevenZipBridge.list(archive, password: "sır-parola").get()
        XCTAssertTrue(listing.headersEncrypted)

        let destination = try workspace.makeDirectory("out")
        let wrong = run(.extract(archive: archive, destination: destination, items: nil, overwrite: .overwrite, password: "wrong"))
        XCTAssertEqual(wrong.code, .wrongPassword)
        let right = run(.extract(archive: archive, destination: destination, items: nil, overwrite: .overwrite, password: "sır-parola"))
        XCTAssertEqual(right.code, .ok, right.error)
        XCTAssertEqual(workspace.contents("out/sub/b.bin"), workspace.contents("src/sub/b.bin"))
    }

    func testZipAESKeepsNamesReadable() throws {
        let archive = workspace.path("secret.zip")
        var options = SevenZipBridge.CreateOptions(format: "zip", password: "zip-pass")
        options.zipAES256 = true
        create(archive, workspace.sources, options)

        let listing = try SevenZipBridge.list(archive, password: nil).get()
        let files = listing.items.filter { !$0.isDirectory }
        XCTAssertEqual(files.count, 3)
        XCTAssertTrue(files.allSatisfy(\.encrypted))
        XCTAssertTrue(files.allSatisfy { $0.method.contains("AES") })

        let destination = try workspace.makeDirectory("out")
        XCTAssertEqual(
            run(.extract(archive: archive, destination: destination, items: nil, overwrite: .overwrite, password: nil)).code,
            .passwordRequired)
        XCTAssertEqual(
            run(.extract(archive: archive, destination: destination, items: nil, overwrite: .overwrite, password: "zip-pass")).code, .ok)
    }

    func testCompressedTarIsReadAsTheTarInside() throws {
        let tar = workspace.path("pack.tar")
        create(tar, workspace.sources, SevenZipBridge.CreateOptions(format: "tar"))
        let archive = workspace.path("pack.tar.gz")
        create(archive, [tar], SevenZipBridge.CreateOptions(format: "gzip"))

        let listing = try SevenZipBridge.list(archive, password: nil).get()
        XCTAssertEqual(listing.type, "tar")
        XCTAssertEqual(listing.container, "gzip")
        XCTAssertEqual(listing.items.count, 4)

        let destination = try workspace.makeDirectory("out")
        let outcome = run(.extract(archive: archive, destination: destination, items: nil, overwrite: .overwrite, password: nil))
        XCTAssertEqual(outcome.code, .ok, outcome.error)
        XCTAssertEqual(workspace.contents("out/sub/b.bin"), workspace.contents("src/sub/b.bin"))
    }

    func testSplitVolumes() throws {
        var options = SevenZipBridge.CreateOptions(format: "7z", level: 0)
        options.volumeSize = 300_000
        create(workspace.path("vol.7z"), workspace.sources, options)
        XCTAssertTrue(workspace.exists("vol.7z.004"))

        let listing = try SevenZipBridge.list(workspace.path("vol.7z.001"), password: nil).get()
        XCTAssertGreaterThanOrEqual(listing.volumes, 4)
    }

    func testNotAnArchive() {
        if case .failure(let failure) = SevenZipBridge.list(workspace.path("src/a.txt"), password: nil) {
            XCTAssertEqual(failure.code, .notArchive)
        } else {
            XCTFail("a text file listed as an archive")
        }
    }

    func testCancelStopsTheOperation() throws {
        let archive = workspace.path("plain.7z")
        create(archive, workspace.sources, SevenZipBridge.CreateOptions(format: "7z"))
        let destination = try workspace.makeDirectory("out")
        let outcome = run(.extract(archive: archive, destination: destination, items: nil, overwrite: .overwrite, password: nil),
                          cancelled: true)
        XCTAssertEqual(outcome.code, .cancelled)
    }

    func testProgressAndItemsReachTheMainQueue() throws {
        let job = SevenZipBridge.Job()
        var counted: [UInt64] = []
        var totals: Set<UInt64> = []
        var items: [String] = []
        job.onProgress = { bytes, total in
            XCTAssertTrue(Thread.isMainThread)
            counted.append(bytes)
            totals.insert(total)
        }
        job.onItem = { items.append($0) }
        let done = expectation(description: "finished")
        job.start(.create(archive: workspace.path("p.7z"), sources: workspace.sources, options: .init(format: "7z"))) { _ in
            done.fulfill()
        }
        wait(for: [done], timeout: 60)
        XCTAssertFalse(counted.isEmpty)
        XCTAssertEqual(counted, counted.sorted())
        XCTAssertEqual(totals.count, 1, "the total changed: \(totals)")
        XCTAssertTrue(counted.allSatisfy { $0 <= totals.first ?? 0 })
        XCTAssertLessThan(counted.first ?? 0, totals.first ?? 0, "the first report is the whole")
        XCTAssertTrue(items.contains { $0.hasSuffix("b.bin") }, "\(items)")
    }

    /// A job's completion may run a window modally, as an operation's question does; another job started meanwhile
    /// still reports its items, progress and completion to the main thread before that window closes.
    func testAnotherJobReportsWhileACompletionRunsAWindowModally() throws {
        let archive = workspace.path("plain.7z")
        create(archive, workspace.sources, SevenZipBridge.CreateOptions(format: "7z"))
        let first = SevenZipBridge.Job(), second = SevenZipBridge.Job()
        var reported: Set<String> = []
        var held = false
        second.onItem = { _ in reported.insert("item") }
        second.onProgress = { _, _ in reported.insert("progress") }
        let done = expectation(description: "the first job's completion returned")
        first.start(.test(archive: archive, password: nil)) { _ in
            MainActor.assumeIsolated {
                let create = SevenZipBridge.Operation.create(archive: self.workspace.path("p.7z"), sources: self.workspace.sources,
                                                             options: .init(format: "7z"))
                second.start(create) { _ in reported.insert("completion") }
                held = Hosting.runModally(until: { reported == ["item", "progress", "completion"] })
            }
            done.fulfill()
        }
        wait(for: [done], timeout: 30)
        XCTAssertTrue(held, "another job's reports waited for the window: \(reported)")
    }
}
