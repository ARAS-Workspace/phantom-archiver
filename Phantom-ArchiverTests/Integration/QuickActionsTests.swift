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

    /// Installing replaces the app's own workflows, in either language, and nothing else: workflows of the user's whose
    /// names start as the app's do stay. Every item whose name began like one of the app's was deleted for good.
    func testInstallingLeavesTheUsersOwnWorkflows() throws {
        let workspace = try Workspace()
        let directory = try workspace.makeDirectory("Services")
        let users = ["Phantom-Archiver: Extract and Trash.workflow", "Phantom-Archiver • Notes.workflow",
                     "Open with Phantom-Archiver Beta.workflow"]
        let other: LocalizationManager.Language = loc.current == .tr ? .en : .tr
        let url = try XCTUnwrap(Bundle.main.url(forResource: other.rawValue, withExtension: "json", subdirectory: "translations"))
        let strings = try JSONDecoder().decode([String: String].self, from: Data(contentsOf: url))
        let earlier = try XCTUnwrap(strings["quick_action_extract_here"]) + ".workflow"
        for name in users + [earlier] {
            try FileManager.default.createDirectory(atPath: "\(directory)/\(name)/Contents", withIntermediateDirectories: true)
        }
        QuickActions.installAll(in: directory, registerWithFinder: false)
        let ours = Set(QuickActions.actions.map { "\($0.name).workflow" })
        XCTAssertEqual(Set(try FileManager.default.contentsOfDirectory(atPath: directory)), ours.union(users))
    }

    /// A language switch rewrites only the workflows whose command calls this copy by its whole path: those of a copy
    /// whose path holds this one's, ~/Applications' beside /Applications', or goes on past it, are left alone. A path
    /// found anywhere in a workflow counted, so the other copy's Quick Actions were made to call this one.
    func testTheWorkflowsOfAnotherCopyAreLeftAlone() throws {
        let workspace = try Workspace()
        for other in ["/Users/u/Applications/Phantom-Archiver.app", "/Applications/Phantom-Archiver.app's copy/Phantom-Archiver.app"] {
            let directory = try workspace.makeDirectory("Services-\(UUID().uuidString)")
            QuickActions.installAll(in: directory, appPath: other, registerWithFinder: false)
            QuickActions.relocalize(in: directory, appPath: "/Applications/Phantom-Archiver.app", registerWithFinder: false)
            let quoted = "'" + other.replacingOccurrences(of: "'", with: "'\\''") + "'"
            for action in QuickActions.actions {
                let workflow = try String(contentsOfFile: "\(directory)/\(action.name).workflow/Contents/document.wflow", encoding: .utf8)
                XCTAssertTrue(workflow.contains("-a \(quoted) "), "\(other): \(action.name)")
            }
        }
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
