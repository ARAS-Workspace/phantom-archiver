import XCTest
@testable import PhantomArchiver

/// A hosted window takes the menus' commands for its model: up the responder chain to the window controller, asked
/// through canPerform, run through perform. A window whose model takes no commands does not answer them at all, so
/// that they go on to the window behind it.
@MainActor
final class HostWindowCommandTests: XCTestCase {
    private var host: Hosted<TestModel, TestView>?

    override func tearDown() {
        host?.dismiss()
        host = nil
    }

    private func shown(_ model: TestModel) throws -> (Hosted<TestModel, TestView>, NSWindow) {
        let made = Hosted(model: model, spec: WindowSpec(chrome: .appKit(title: { _ in "Commands" }))) { TestView(model: $0) }
        host = made
        made.present(.window)
        return (made, try XCTUnwrap(made.window))
    }

    func testAMenuCommandReachesTheModelThroughTheResponderChain() throws {
        let model = TestModel()
        model.takesCommands = true
        model.allowed = [.expandAll]
        let (host, window) = try shown(model)
        XCTAssertTrue(window.nextResponder === host)
        let item = NSMenuItem(.expandAll, title: "Expand All", appTarget: nil)
        XCTAssertTrue(window.firstResponder?.tryToPerform(.performCommand, with: item) ?? false)
        XCTAssertEqual(model.performed, [.expandAll])
    }

    func testValidationAsksTheModel() throws {
        let model = TestModel()
        model.takesCommands = true
        model.allowed = [.expandAll]
        let (host, _) = try shown(model)
        XCTAssertTrue(host.validateMenuItem(NSMenuItem(.expandAll, title: "Expand All", appTarget: nil)))
        XCTAssertFalse(host.validateMenuItem(NSMenuItem(.collapseAll, title: "Collapse All", appTarget: nil)))
        XCTAssertTrue(host.validateMenuItem(NSMenuItem(title: "Close", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "")))
    }

    /// A command that shows and hides something, as Show and Hide Preview are one item, reads as its window stands when
    /// the window validates it, and as off when the app delegate does, with no window to ask; another item keeps its
    /// title.
    func testAShowAndHideCommandReadsAsItsWindowStands() throws {
        let model = TestModel()
        model.takesCommands = true
        model.allowed = [.showPreview, .expandAll]
        let (host, _) = try shown(model)
        let item = NSMenuItem(.showPreview, title: "", appTarget: nil)
        XCTAssertTrue(host.validateMenuItem(item))
        XCTAssertEqual(item.title, loc.t("action_show_preview"))
        model.on = [.showPreview]
        XCTAssertTrue(host.validateMenuItem(item))
        XCTAssertEqual(item.title, loc.t("action_hide_preview"))
        XCTAssertFalse(try XCTUnwrap(AppDelegate.shared).validateMenuItem(item), "a window's command is the app's")
        XCTAssertEqual(item.title, loc.t("action_show_preview"), "with no window the item still reads as the last window stood")
        let other = NSMenuItem(.expandAll, title: "Expand All", appTarget: nil)
        XCTAssertTrue(host.validateMenuItem(other))
        XCTAssertEqual(other.title, "Expand All")
    }

    func testAWindowWhoseModelTakesNoCommandsLetsThemPass() throws {
        let model = TestModel()
        model.allowed = [.expandAll]
        let (host, window) = try shown(model)
        let item = NSMenuItem(.expandAll, title: "Expand All", appTarget: nil)
        XCTAssertFalse(host.responds(to: .performCommand))
        XCTAssertFalse(window.firstResponder?.tryToPerform(.performCommand, with: item) ?? true)
        XCTAssertEqual(model.performed, [])
        model.takesCommands = true
        XCTAssertTrue(host.responds(to: .performCommand))
        XCTAssertTrue(window.firstResponder?.tryToPerform(.performCommand, with: item) ?? false)
        XCTAssertEqual(model.performed, [.expandAll])
    }
}
