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
