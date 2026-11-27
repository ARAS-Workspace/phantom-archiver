import XCTest
@testable import PhantomArchiver

/// Files Finder, the Dock and the Open Quick Action hand to the running app (application(_:openFiles:)): an archive
/// opens in a window, files handed over within 0.2 s of one another are taken together, and none is opened while a
/// window runs modally, as a question does; they wait and open once it has ended. No test handed files over this way:
/// the tests opened them from the command line or through handleOpen.
@MainActor
final class OpenFilesTests: XCTestCase {
    /// Keeps the item count and the archive's path of each Create Archive form it is asked to show, and cancels it;
    /// every other question fails the test.
    private final class Forms: Prompter {
        private(set) var itemCounts: [Int] = []
        private(set) var paths: [String] = []

        func ask(_ question: Question) -> Answer {
            XCTFail("asked \(question.title.read(loc))")
            return Answer(button: max(question.buttons.count - 1, 0))
        }

        func report(_ report: Report) { XCTFail("reported \(report.title): \(report.detail)") }

        func askPassword(archiveName: String, wrong: Bool) -> String? {
            XCTFail("asked for the password of \(archiveName)")
            return nil
        }

        func askOverwrite(existing: [String], dest: String) -> Dialogs.OverwriteMode {
            XCTFail("asked to overwrite \(existing)")
            return .cancel
        }

        func choose(_ panel: Panel) -> [URL] { [] }
        func open(_ url: URL) {}

        func createArchive(_ form: CompressFormModel, on host: NSWindow?, completion: @escaping (CompressOptions?) -> Void) {
            itemCounts.append(MainActor.assumeIsolated { form.itemCount })
            paths.append(MainActor.assumeIsolated { form.path })
            completion(nil)
        }
    }

    private var workspace: Workspace!
    private var app: AppDelegate!

    override func setUpWithError() throws {
        workspace = try Workspace()
        app = try XCTUnwrap(AppDelegate.shared)
        settle()
    }

    override func tearDown() {
        settle()
        app = nil
        workspace = nil
    }

    /// Leaves the app's windows as the host launched with them, one empty window, made before any other is closed: an
    /// archive handed over opens in the empty window, and closing the last window quits the host.
    private func settle() {
        let empty = app.windows.first { $0.model.info == nil && $0.model.archivePath == nil } ?? app.showEmptyWindow()
        for controller in app.windows where controller !== empty { controller.close() }
        empty.show()
    }

    private func resolved(_ path: String) -> String { URL(fileURLWithPath: path).resolvingSymlinksInPath().path }

    private func archive(_ name: String) -> String {
        let path = workspace.path(name)
        create(path, [workspace.path("src/a.txt")], SevenZipBridge.CreateOptions(format: "zip"))
        return path
    }

    private func shown(_ path: String) -> Bool {
        app.windows.contains { $0.model.archivePath == resolved(path) }
    }

    func testAnArchiveHandedOverOpensInAWindow() throws {
        let path = archive("handed.zip")
        withPrompter(Forms()) {
            app.application(NSApp, openFiles: [path])
            XCTAssertFalse(shown(path), "opened before the files handed over with it were gathered")
            XCTAssertTrue(Hosting.eventually { shown(path) })
        }
    }

    /// Files handed over in two calls at once are one Create Archive of both, not one of each.
    func testFilesHandedOverTogetherAreTakenTogether() {
        let forms = Forms()
        withPrompter(forms) {
            app.application(NSApp, openFiles: [workspace.path("src/a.txt")])
            app.application(NSApp, openFiles: [workspace.path("src/sub")])
            XCTAssertTrue(Hosting.eventually { !forms.itemCounts.isEmpty })
            Hosting.spin(0.5)
        }
        XCTAssertEqual(forms.itemCounts, [2])
    }

    /// Finder and a drop onto a window take items by one rule: one item given twice, itself and through a link to it, is
    /// taken once, and each item is taken as it was given, a link by its own name. Finder took a link by its target's
    /// name, so Create Archive named the archive after the target, and a drop took an item and a link to it as two.
    func testFinderAndADropTakeItemsByOneRule() throws {
        let folder = workspace.path("src/sub"), link = workspace.path("Link to sub")
        try FileManager.default.createSymbolicLink(atPath: link, withDestinationPath: folder)
        let forms = Forms()
        let window = try XCTUnwrap(app.windows.first)
        withPrompter(forms) {
            app.application(NSApp, openFiles: [link])
            XCTAssertTrue(Hosting.eventually { forms.itemCounts.count == 1 })
            window.handleDrop([URL(fileURLWithPath: folder), URL(fileURLWithPath: link)])
            XCTAssertTrue(Hosting.eventually { forms.itemCounts.count == 2 })
        }
        XCTAssertEqual(forms.itemCounts, [1, 1], "the drop took the folder and the link to it as two")
        XCTAssertEqual(forms.paths.map { ($0 as NSString).deletingPathExtension }, [link, folder], "\(forms.paths)")
    }

    /// Files handed over while the app has no window, as when Finder starts it with them, leave an empty window once
    /// their Create Archive is cancelled, so the app is not left up with nothing to show. The test host does not quit
    /// when its last window closes.
    func testACancelledFormWithNoWindowLeavesAnEmptyOne() {
        for controller in app.windows { controller.close() }
        XCTAssertTrue(app.windows.isEmpty)
        let forms = Forms()
        withPrompter(forms) {
            app.application(NSApp, openFiles: [workspace.path("src/sub")])
            XCTAssertTrue(Hosting.eventually { !forms.itemCounts.isEmpty })
        }
        XCTAssertTrue(Hosting.eventually { app.windows.count == 1 }, "\(app.windows.count) windows")
        XCTAssertNil(app.windows.first?.model.archivePath)
    }

    /// An archive handed over while a window runs modally waits for the run to end, and opens then.
    func testFilesWaitForAWindowRunModally() {
        let path = archive("waiting.zip")
        var handed: Date?
        var openedInTheRun = false
        withPrompter(Forms()) {
            _ = Hosting.runModally(until: {
                if handed == nil {
                    handed = Date()
                    self.app.application(NSApp, openFiles: [path])
                }
                if self.shown(path) { openedInTheRun = true }
                return Date().timeIntervalSince(handed ?? Date()) > 1.5
            })
            XCTAssertFalse(openedInTheRun, "opened while a window ran modally")
            XCTAssertTrue(Hosting.eventually(within: 3) { shown(path) }, "never opened once the run had ended")
        }
    }
}
