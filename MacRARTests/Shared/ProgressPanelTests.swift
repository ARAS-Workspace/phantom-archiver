import XCTest
@testable import MacRAR

/// An operation that finishes at once must not put the progress panel on screen: ordering it in
/// and out within a few milliseconds left the following result alert returning without the user. And an operation lets
/// go of its progress window once it ends.
final class ProgressPanelTests: XCTestCase {
    private func spin(_ seconds: TimeInterval) {
        RunLoop.main.run(until: Date(timeIntervalSinceNow: seconds))
    }

    func testInstantOperationNeverShowsThePanel() throws {
        let panel = ProgressPanel(title: "instant")
        let window = try XCTUnwrap(panel.window)
        panel.show(on: nil)
        XCTAssertFalse(window.isVisible, "the panel went on screen before the operation had run for showDelay")
        panel.dismiss()
        spin(ProgressPanel.showDelay + 0.3)
        XCTAssertFalse(window.isVisible)
    }

    func testLongOperationShowsThePanelUntilDismissed() throws {
        let panel = ProgressPanel(title: "long")
        panel.show(on: nil)
        spin(ProgressPanel.showDelay + 0.3)
        let window = try XCTUnwrap(panel.window)
        XCTAssertTrue(window.isVisible)
        panel.dismiss()
        XCTAssertFalse(window.isVisible)
    }

    /// The progress windows the app has made and not let go of: a window still in NSApp.windows once closed.
    private func progressWindows() -> Int { NSApp.windows.filter { $0.windowController is ProgressPanel }.count }

    private func wait(until done: () -> Bool) {
        let end = Date(timeIntervalSinceNow: 30)
        while !done(), Date() < end { spin(0.05) }
    }

    /// An operation lets go of its progress window once it ends, through 7-Zip and through rar when it is fetched. The
    /// window and the job held each other, so every operation left its window behind, with the name of every file it
    /// worked on: three tests of an archive left three windows.
    func testAnOperationLetsGoOfItsProgressWindowIsAKnownIssue() throws {
        setDebugAnswers()
        defer { clearDebugAnswers() }
        let workspace = try Workspace()
        let archive = workspace.path("kept.zip")
        update(archive, workspace.sources, SevenZipBridge.UpdateOptions(format: "zip"))
        guard case .ok(let info) = ArchiveReader.list(archive, password: nil) else { return XCTFail("\(archive) does not list") }
        spin(0.3)
        let before = progressWindows()
        var tested = false
        _ = printed {
            Ops.test(info: info, password: nil, host: nil) { _, _ in tested = true }
            wait { tested }
        }
        XCTAssertTrue(tested)
        if let rar = try? RarTool.locate() {
            let defaults = UserDefaults.standard
            let arguments = defaults.volatileDomain(forName: UserDefaults.argumentDomain)
            defaults.removeVolatileDomain(forName: UserDefaults.argumentDomain)
            defaults.setVolatileDomain(arguments.merging(["RarPath": rar.url.path]) { $1 }, forName: UserDefaults.argumentDomain)
            defer {
                defaults.removeVolatileDomain(forName: UserDefaults.argumentDomain)
                defaults.setVolatileDomain(arguments, forName: UserDefaults.argumentDomain)
            }
            var ran = false
            Ops.runRar(title: "rar", args: ["-iver"], host: nil) { _ in ran = true }
            wait { ran }
            XCTAssertTrue(ran)
        }
        spin(0.3)
        XCTExpectFailure("the window and the job hold each other once the operation has ended") {
            XCTAssertEqual(progressWindows(), before)
        }
    }
}
