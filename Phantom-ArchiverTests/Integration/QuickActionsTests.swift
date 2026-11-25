import XCTest
@testable import PhantomArchiver

/// Every Finder Quick Action calls the app with a command-line mode it understands.
final class QuickActionsTests: XCTestCase {
    func testEveryQuickActionFlagIsAMode() {
        for flag in QuickActions.actions.compactMap(\.flag) {
            XCTAssertNotNil(LaunchArguments([flag, "/a/x.zip"]).command, flag)
        }
    }

    /// The language tests switch the host's language; the host must not rename the user's real Quick Actions.
    func testTheTestHostDoesNotOwnTheQuickActions() {
        XCTAssertFalse(QuickActions.ownedByThisCopy, Bundle.main.bundlePath)
    }

    /// A launch writes the Quick Actions again when the copy's path, version or build differs from the one that wrote
    /// them last. The stamp named the path and the build alone, which project.yml sets to 1 and bump.sh leaves as it
    /// is, so an update put in place kept the earlier release's Quick Actions.
    func testAnUpdateInPlaceWritesTheQuickActionsAgain() {
        func stamp(_ path: String, _ version: String, _ build: String) -> String {
            QuickActions.stamp(bundlePath: path, info: ["CFBundleShortVersionString": version, "CFBundleVersion": build])
        }
        let installed = stamp("/Applications/Phantom-Archiver.app", "1.0.0", "1")
        XCTAssertEqual(stamp("/Applications/Phantom-Archiver.app", "1.0.0", "1"), installed)
        XCTAssertNotEqual(stamp("/Applications/Phantom-Archiver.app", "1.1.0", "1"), installed, "another version")
        XCTAssertNotEqual(stamp("/Applications/Phantom-Archiver.app", "1.0.0", "2"), installed, "another build")
        XCTAssertNotEqual(stamp("/Users/u/Applications/Phantom-Archiver.app", "1.0.0", "1"), installed, "another place")
    }

    func testInstallWritesAWorkflowPerAction() throws {
        let workspace = try Workspace()
        let directory = try workspace.makeDirectory("Services")
        XCTAssertEqual(QuickActions.installAll(in: directory, registerWithFinder: false), QuickActions.actions.count)
        for action in QuickActions.actions {
            let workflow = try String(contentsOfFile: "\(directory)/\(action.name).workflow/Contents/document.wflow", encoding: .utf8)
            XCTAssertTrue(workflow.contains(Bundle.main.bundlePath), action.name)
            XCTAssertTrue(workflow.contains(action.flag.map { "--args \($0) " } ?? "open -a "), action.name)
        }
    }
}
