import XCTest
@testable import PhantomArchiver

/// The app's temporary copies carry the process that made them in their names, and a launch removes those of a copy
/// of the app that is no longer running, what a crash or a forced quit left, decrypted copies among them. It leaves a
/// running copy's folders, folders named the earlier way and anything else in the folder; a test run sweeps only the
/// folder PHANTOM_ARCHIVER_DEBUG_SWEEP names, never the temporary folder it shares with the user's own copy. They
/// stayed until macOS cleared the temporary folder.
final class TempDirsTests: XCTestCase {
    private var workspace: Workspace!

    override func setUpWithError() throws {
        workspace = try Workspace()
    }

    override func tearDown() {
        workspace = nil
    }

    private func contents(_ folder: String) -> Set<String> {
        Set((try? FileManager.default.contentsOfDirectory(atPath: folder)) ?? [])
    }

    private func makeCopies(_ names: [String], in folder: String) throws {
        for name in names {
            let copy = (folder as NSString).appendingPathComponent(name)
            try FileManager.default.createDirectory(atPath: copy, withIntermediateDirectories: true)
            try Data("copy\n".utf8).write(to: URL(fileURLWithPath: copy).appendingPathComponent("a.txt"))
        }
    }

    /// The process number of a process that has ended.
    private func endedProcess() throws -> pid_t {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/true")
        try process.run()
        process.waitUntilExit()
        return process.processIdentifier
    }

    func testACopysNameCarriesItsProcess() {
        for kind in TempDirs.Kind.allCases {
            let name = (TempDirs.make(kind) as NSString).lastPathComponent
            XCTAssertTrue(name.hasPrefix("\(kind.rawValue)-\(getpid())-"), name)
            XCTAssertEqual(TempDirs.owner(of: name), getpid(), name)
        }
    }

    /// A process counts as running while it is there, whoever runs it: launchd, root's, answers that it may not be
    /// signalled, which is no reason to take its copies.
    func testAProcessRunsWhileItIsThere() throws {
        XCTAssertTrue(TempDirs.isRunning(getpid()))
        XCTAssertTrue(TempDirs.isRunning(1), "another user's process")
        XCTAssertFalse(TempDirs.isRunning(try endedProcess()))
    }

    /// Each kind of copy whose process has ended goes; this process's own, a running one's, one named the earlier way
    /// (with no process), and folders whose names only look alike stay.
    func testTheCopiesOfEndedProcessesAreSwept() throws {
        let folder = try workspace.makeDirectory("tmp")
        let ended = TempDirs.Kind.allCases.map { "\($0.rawValue)-99999-\(UUID().uuidString)" }
        let kept = ["ql-\(getpid())-\(UUID().uuidString)", "open-4242-\(UUID().uuidString)", "open-\(UUID().uuidString)",
                    "notes-99999-\(UUID().uuidString)", "ql-99999-copy", "7zip-apple-AbC123"]
        try makeCopies(ended + kept, in: folder)
        TempDirs.sweep(in: folder) { $0 == 4242 }
        XCTAssertEqual(contents(folder), Set(kept))
    }

    /// A launch sweeps: a second copy of the app, started on a folder of the test's, removes the copy of a process that
    /// has ended there and leaves the one named the earlier way. Without that folder a copy in a test run sweeps
    /// nothing: the temporary folder it shares with the user's own copy keeps such a copy.
    func testALaunchSweepsTheFolderItIsGiven() throws {
        let folder = try workspace.makeDirectory("tmp")
        let ended = "ql-\(try endedProcess())-\(UUID().uuidString)"
        let earlier = "ql-\(UUID().uuidString)"
        try makeCopies([ended, earlier], in: folder)
        let exit = try launchApp([], environment: [.sweep: folder, .snapshot: workspace.path("shot"), .snapshotDelay: "2"])
        XCTAssertEqual(exit.status, 0, exit.output)
        XCTAssertEqual(contents(folder), [earlier])

        let shared = (NSTemporaryDirectory() as NSString).appendingPathComponent("ql-\(try endedProcess())-\(UUID().uuidString)")
        try FileManager.default.createDirectory(atPath: shared, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(atPath: shared) }
        let unswept = try launchApp([], environment: [.snapshot: workspace.path("shot-shared"), .snapshotDelay: "2"])
        XCTAssertEqual(unswept.status, 0, unswept.output)
        XCTAssertTrue(FileManager.default.fileExists(atPath: shared), "a test run swept the shared temporary folder")
    }
}
