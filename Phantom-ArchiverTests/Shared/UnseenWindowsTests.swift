import XCTest
@testable import PhantomArchiver

/// PHANTOM_ARCHIVER_DEBUG_UNSEEN keeps every window the app builds transparent and deaf to the mouse while the tests
/// run, the archives they open out of Open Recent, and their frames, columns, sort order and toolbars out of what
/// AppKit saves in the app's defaults: the scheme's test action sets it for the test host from its launch on, and
/// launchApp for the copies it starts. Without it, the windows are the ones a user sees, and save their state.
@MainActor
final class UnseenWindowsTests: XCTestCase {
    private func isUnseen(_ window: NSWindow?) -> Bool { window?.alphaValue == 0 && window?.ignoresMouseEvents == true }

    /// What AppKit saves for archive windows in the app's defaults: the frame, the columns and sort order, the toolbar.
    private static let savedStateKeys = [
        "NSWindow Frame ArchiveWindow", "NSTableView Sort Ordering v2 ArchiveOutline", "NSTableView Columns v3 ArchiveOutline",
        "NSTableView Supports v2 ArchiveOutline", "NSToolbar Configuration ArchiveWindow",
    ]

    /// The saved state as the user's defaults hold it now.
    private func savedState() throws -> [String: NSObject] {
        let domain = UserDefaults.standard.persistentDomain(forName: try XCTUnwrap(Bundle.main.bundleIdentifier)) ?? [:]
        return domain.filter { Self.savedStateKeys.contains($0.key) }.compactMapValues { $0 as? NSObject }
    }

    /// The progress and Create Archive windows as the app builds them, and with `archive` an archive window, none of them
    /// shown. The controllers are returned with their windows, which they are the delegates of.
    private func builtWindows(archive: Bool = true) -> [(name: String, controller: NSWindowController)] {
        (archive ? [("archive", ArchiveWindow.make().host!)] : [])
            + [("progress", ProgressWindow.make(OperationProgress(action: "progress_testing", archive: "/a/unseen.zip"))),
               ("Create Archive", CompressWindow.make(CompressFormModel(options: CompressOptions(archivePath: "/a/x.zip"), itemCount: 1)))]
    }

    func testTheTestRunKeepsEveryWindowOfTheAppUnseen() throws {
        XCTAssertTrue(UnseenWindows.isOn, "the scheme's test action does not set \(DebugVariable.unseen.name)")
        let launched = try XCTUnwrap(AppDelegate.shared).windows
        XCTAssertFalse(launched.isEmpty)
        for controller in launched {
            XCTAssertTrue(isUnseen(controller.window), "the window the test host opened at launch shows")
        }
        let settings: (name: String, controller: NSWindowController) = ("Settings", SettingsWindow.make(SettingsModel()))
        for (name, controller) in builtWindows() + [settings] {
            XCTAssertTrue(isUnseen(controller.window), "the \(name) window shows")
            controller.close()
        }
    }

    /// Without the variable the windows are a user's: they show and take the mouse, and an archive window keeps its
    /// frame and columns under the names AppKit saves them by. No archive window is built that way here, as one with
    /// those names writes into the user's settings: the names are read as the window takes them, an unseen window takes
    /// none (testTheWindowsATestOpensLeaveTheSavedWindowStateAsItWas), and the user's saved state is the same afterwards. The test built a user's archive window and wrote the
    /// saved state back afterwards; once, a run still left a moved frame in the user's settings.
    func testAUserSeesTheWindows() throws {
        let before = try savedState()
        withoutEnvironment([.unseen]) {
            XCTAssertFalse(UnseenWindows.isOn)
            for (name, controller) in builtWindows(archive: false) {
                XCTAssertEqual(controller.window?.alphaValue, 1, "the \(name) window")
                XCTAssertEqual(controller.window?.ignoresMouseEvents, false, "the \(name) window")
                controller.close()
            }
            XCTAssertEqual(ArchiveWindow.frameAutosaveName, "ArchiveWindow")
            XCTAssertEqual(ArchiveOutlineController.columnsAutosaveName, "ArchiveOutline")
        }
        XCTAssertEqual(try savedState(), before, "the user's saved state changed")
    }

    /// A test run never brings the app to the front, as a user's copy does when it opens a window: its windows are
    /// transparent, and the keys typed in the app the user was in went to them, once a Return that pressed Create in a
    /// copy's Create Archive. A copy started by launchApp is never made the active app, and only Dialogs brings the app
    /// forward. The copy says, as it saves its windows, whether it is the active app: an app that has quit is no longer
    /// named in the workspace's notice that it was activated.
    func testATestRunNeverComesToTheFront() throws {
        XCTAssertFalse(Dialogs.bringsAppForward)
        withoutEnvironment([.unseen]) { XCTAssertTrue(Dialogs.bringsAppForward) }

        let workspace = try Workspace()
        let exit = try launchApp([], environment: [.snapshot: workspace.path("shot"), .snapshotDelay: "2"])
        XCTAssertEqual(exit.status, 0, exit.output)
        XCTAssertTrue(exit.output.contains(" active false"), "a copy came to the front: \(exit.output)")

        let files = try XCTUnwrap(FileManager.default.enumerator(at: Repository.sources, includingPropertiesForKeys: nil))
        var found: [String] = []
        for case let url as URL in files where url.pathExtension == "swift" && url.lastPathComponent != "Dialogs.swift" {
            let lines = try String(contentsOf: url, encoding: .utf8).components(separatedBy: "\n")
            for (index, line) in lines.enumerated() where line.contains("NSApp.activate") {
                found.append("\(url.lastPathComponent):\(index + 1)")
            }
        }
        XCTAssertEqual(found, [], "the app is brought forward outside Dialogs")
    }

    /// A copy started by launchApp opens its empty window unseen, and PHANTOM_ARCHIVER_SNAPSHOT still draws it.
    func testACopyOfTheAppKeepsItsWindowsUnseen() throws {
        let workspace = try Workspace()
        let exit = try launchApp([], environment: [
            .snapshot: workspace.path("shot"), .snapshotDelay: "2",
        ])
        XCTAssertEqual(exit.status, 0, exit.output)
        XCTAssertTrue(workspace.exists("shot-0.png"), exit.output)
        XCTAssertTrue(exit.output.contains("alpha 0.0"), exit.output)
        XCTAssertFalse(exit.output.contains("alpha 1.0"), exit.output)
    }

    /// An archive a test opens stays out of the user's Open Recent. The tests had filled it with archives deleted right
    /// after, which the menu leaves out, so it showed nothing.
    func testTheArchivesATestOpensStayOutOfOpenRecent() throws {
        let workspace = try Workspace()
        let archive = workspace.path("recent.zip")
        create(archive, workspace.sources, SevenZipBridge.CreateOptions(format: "zip"))
        let controller = ArchiveWindow.make()
        defer { controller.close() }
        controller.open(archive)
        XCTAssertNotNil(controller.model.info)
        let recent = NSDocumentController.shared.recentDocumentURLs.map { $0.resolvingSymlinksInPath().path }
        XCTAssertFalse(recent.contains(URL(fileURLWithPath: archive).resolvingSymlinksInPath().path), "\(recent)")
    }

    /// An archive window a test opens leaves the frame, columns, sort order and toolbar the user's windows saved as
    /// they were. AppKit saves them in the app's own defaults under the window's, the outline's and the toolbar's
    /// autosave names, and every test that opened an archive window rewrote the user's saved frame, a little taller
    /// each time (measured: 990 × 1187 became 990 × 1202 in one run).
    func testTheWindowsATestOpensLeaveTheSavedWindowStateAsItWas() throws {
        let before = try savedState()
        let controller = ArchiveWindow.make()
        XCTAssertEqual(controller.window?.frameAutosaveName, "")
        XCTAssertNil(controller.list.outline.autosaveName)
        // The toolbar cannot be rearranged, so nothing about it is saved for a user either
        XCTAssertEqual(controller.window?.toolbar?.autosavesConfiguration, false)
        controller.show()
        controller.list.outline.sortDescriptors = [NSSortDescriptor(key: "size", ascending: false)]
        controller.close()
        XCTAssertEqual(try savedState(), before)
    }
}
