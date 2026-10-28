import AppKit
import SwiftUI
import XCTest
@testable import PhantomArchiver

/// A hosted window's AppKit toolbar, built from a ToolbarSpec, and its title and subtitle: each button and menu item
/// runs its command through the window's model and is enabled as the model allows, the search field reaches the
/// model, the texts follow the language, the button with a menu is named for VoiceOver, and the title and subtitle follow
/// the model. The language managers save to a suite of the class's own.
@MainActor
final class HostWindowToolbarTests: XCTestCase {
    private typealias Model = ToolbarTestModel

    private struct Content: View {
        var body: some View { Text(verbatim: "content") }
    }

    private let suiteName = "Phantom-ArchiverTests-HostWindowToolbarTests"
    private var defaults: UserDefaults!
    private var manager: LocalizationManager!

    override func setUpWithError() throws {
        defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defaults.removePersistentDomain(forName: suiteName)
        manager = LocalizationManager.preview(.en, defaults: defaults)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suiteName)
        defaults = nil
        manager = nil
    }

    private let spec = ToolbarSpec(name: "TestToolbar", style: .expanded, items: [
        .menu(.extractTo, symbol: "arrow.down.circle", label: "toolbar_extract", tip: "toolbar_extract_tooltip",
              items: [(.extractHere, "toolbar_extract_here"), (.extractToFolder, "toolbar_extract_folder")]),
        .command(.testArchive, symbol: "checkmark.shield", label: "toolbar_test", tip: "toolbar_test_tooltip"),
        .flexibleSpace,
        .search(label: "search_label", placeholder: "search_placeholder"),
    ])

    private func host(_ model: Model) -> Hosted<Model, Content> {
        // Resizable and wide from the start, as the archive window: a window that starts small and grows to its content
        // squeezes the toolbar's title to no width while it lays out, which AppKit logs as conflicting constraints
        var windowSpec = WindowSpec(chrome: .appKit(title: { _ in model.name }), style: [.titled, .closable, .resizable],
                                    sizing: .resizable(min: NSSize(width: 600, height: 200), initial: NSSize(width: 900, height: 300)))
        windowSpec.subtitle = { loc in loc.t("status_matches", model.name.count) }
        windowSpec.toolbar = spec
        return Hosted(model: model, spec: windowSpec, localization: manager) { _ in Content() }
    }

    private func items(_ host: HostWindow) throws -> [NSToolbarItem] { try XCTUnwrap(host.window?.toolbar?.items) }

    func testTheItemsAreBuiltFromTheSpec() throws {
        let host = host(Model())
        defer { host.close() }
        let toolbar = try XCTUnwrap(host.window?.toolbar)
        XCTAssertFalse(toolbar.allowsUserCustomization)
        XCTAssertFalse(toolbar.autosavesConfiguration, "the toolbar's configuration would be saved in the user's settings")
        XCTAssertEqual(host.window?.toolbarStyle, .expanded, "the style is not the spec's")
        let items = toolbar.items
        XCTAssertEqual(items.map(\.label), [manager.t("toolbar_extract"), manager.t("toolbar_test"), "", manager.t("search_label")])
        XCTAssertEqual(items.map(\.toolTip), [manager.t("toolbar_extract_tooltip"), manager.t("toolbar_test_tooltip"), nil, nil])
        let menu = try XCTUnwrap(items[0] as? NSMenuToolbarItem)
        XCTAssertEqual(menu.menu.items.map(\.title), [manager.t("toolbar_extract_here"), manager.t("toolbar_extract_folder")])
        XCTAssertEqual(items[2].itemIdentifier, .flexibleSpace)
        XCTAssertEqual((items[3] as? NSSearchToolbarItem)?.searchField.placeholderString, manager.t("search_placeholder"))
    }

    /// Each button, the button with a menu itself and each of its menu items run their commands, sent up the responder
    /// chain to the window, as AppKit sends them.
    func testTheButtonsAndMenuItemsRunTheirCommands() throws {
        let model = Model()
        let host = host(model)
        defer { host.close() }
        let items = try items(host)
        let menu = try XCTUnwrap(items[0] as? NSMenuToolbarItem)
        let senders: [Any] = [menu, menu.menu.items[0], menu.menu.items[1], items[1]]
        for sender in senders {
            XCTAssertEqual((sender as? NSToolbarItem)?.action ?? (sender as? NSMenuItem)?.action, .performCommand)
            XCTAssertNil((sender as? NSToolbarItem)?.target ?? (sender as? NSMenuItem)?.target, "sent to one responder")
            host.performCommand(sender)
        }
        XCTAssertEqual(model.performed, [.extractTo, .extractHere, .extractToFolder, .testArchive])
    }

    func testAButtonIsEnabledAsTheModelAllows() throws {
        let model = Model()
        let host = host(model)
        defer { host.close() }
        let test = try items(host)[1]
        XCTAssertTrue(host.validateToolbarItem(test))
        model.allowed.remove(.testArchive)
        XCTAssertFalse(host.validateToolbarItem(test))
        host.performCommand(test)
        XCTAssertEqual(model.performed, [], "a refused command ran")
    }

    /// The button with a menu is enabled as the model allows when AppKit validates the toolbar, as the other buttons
    /// are. AppKit left it enabled whatever the window answered.
    func testTheButtonWithAMenuIsEnabledAsTheModelAllows() throws {
        let model = Model()
        let host = host(model)
        host.present(.window)
        defer { host.dismiss() }
        let toolbar = try XCTUnwrap(host.window?.toolbar)
        let menu = try XCTUnwrap(toolbar.items.first as? NSMenuToolbarItem)
        model.allowed.remove(.extractTo)
        toolbar.validateVisibleItems()
        XCTAssertFalse(menu.isEnabled, "the model refuses it")
        model.allowed.insert(.extractTo)
        toolbar.validateVisibleItems()
        XCTAssertTrue(menu.isEnabled, "the model allows it")
    }

    func testTheSearchFieldReachesTheModel() throws {
        let model = Model()
        let host = host(model)
        defer { host.close() }
        let field = try XCTUnwrap(try items(host).compactMap { $0 as? NSSearchToolbarItem }.first).searchField
        field.stringValue = "ılık"
        XCTAssertTrue(field.sendAction(field.action, to: field.target))
        XCTAssertEqual(model.searched, ["ılık"])
    }

    func testTheTextsFollowTheLanguage() throws {
        let host = host(Model())
        defer { host.close() }
        manager.current = .tr
        let items = try items(host)
        XCTAssertEqual(items[0].label, manager.t("toolbar_extract"))
        XCTAssertEqual(items[0].image?.accessibilityDescription, manager.t("toolbar_extract"), "VoiceOver kept the old name")
        XCTAssertEqual(items[1].toolTip, manager.t("toolbar_test_tooltip"))
        XCTAssertEqual((items[0] as? NSMenuToolbarItem)?.menu.items.first?.title, manager.t("toolbar_extract_here"))
        XCTAssertEqual((items[3] as? NSSearchToolbarItem)?.searchField.placeholderString, manager.t("search_placeholder"))
        XCTAssertNotEqual(manager.t("toolbar_extract_here"), LocalizationManager.preview(.en, defaults: defaults).t("toolbar_extract_here"))
    }

    /// The title and subtitle follow what they read: the model, as an archive opening, and the language.
    func testTheTitleAndSubtitleFollowTheModelAndTheLanguage() throws {
        let model = Model()
        let host = host(model)
        defer { host.close() }
        let window = try XCTUnwrap(host.window)
        XCTAssertEqual(window.title, "first.zip")
        XCTAssertEqual(window.subtitle, manager.t("status_matches", 9))
        model.name = "second.7z"
        XCTAssertTrue(Hosting.eventually { window.title == "second.7z" }, window.title)
        XCTAssertTrue(Hosting.eventually { window.subtitle == self.manager.t("status_matches", 9) })
        manager.current = .tr
        XCTAssertTrue(Hosting.eventually { window.subtitle == self.manager.t("status_matches", 9) }, window.subtitle)
    }

    /// A resizable window keeps the size it starts at while it takes its content. Given the content's own size, still
    /// empty, it shrank for a moment and squeezed the toolbar's title to 9 pt, which AppKit logged as conflicting
    /// constraints whenever an archive window was made.
    func testAResizableWindowNeverShrinksWhileItTakesItsContent() throws {
        var widths: [CGFloat] = []
        let observer = NotificationCenter.default.addObserver(forName: NSWindow.didResizeNotification, object: nil, queue: nil) { note in
            if let window = note.object as? NSWindow, window.toolbar?.identifier == "TestToolbar" { widths.append(window.frame.width) }
        }
        let host = host(Model())
        NotificationCenter.default.removeObserver(observer)
        defer { host.close() }
        XCTAssertEqual(host.window?.contentLayoutRect.width, 900)
        XCTAssertTrue(widths.allSatisfy { $0 >= 900 }, "the window shrank to \(widths.min() ?? 0) pt on the way")
    }

    /// VoiceOver names the button with a menu as its label says, and a test can press it, unlike SwiftUI's.
    func testTheButtonWithAMenuIsNamedForVoiceOver() throws {
        let model = Model()
        let host = host(model)
        host.present(.window)
        defer { host.dismiss() }
        let window = try XCTUnwrap(host.window)
        XCTAssertTrue(Hosting.wakeAccessibility(of: window))
        func flat(_ element: AnyObject) -> [AnyObject] {
            [element] + ((element.accessibilityChildren?() ?? nil) ?? []).flatMap { flat($0 as AnyObject) }
        }
        let named = flat(window).filter {
            let name = manager.t("toolbar_extract")
            return ($0.accessibilityLabel?() ?? nil) == name || ($0.accessibilityTitle?() ?? nil) == name
        }
        XCTAssertFalse(named.isEmpty, "the button with a menu has no name")
    }

    /// The app's icon stands before the title: a navigational item, which a unified toolbar puts at its leading edge,
    /// showing the app's icon as tall as a button with its label. It runs nothing, stays enabled whatever the window
    /// allows (a disabled item is drawn dimmed), has no label and VoiceOver passes over it. The archive window's
    /// toolbar starts with it.
    func testTheAppsIconStandsBeforeTheTitle() throws {
        var windowSpec = WindowSpec(chrome: .appKit(title: { _ in "first.zip" }), style: [.titled, .closable, .resizable],
                                    sizing: .resizable(min: NSSize(width: 600, height: 200), initial: NSSize(width: 900, height: 300)))
        windowSpec.toolbar = ToolbarSpec(name: "IconToolbar", style: .unified, items: [
            .appIcon, .command(.testArchive, symbol: "checkmark.shield", label: "toolbar_test", tip: "toolbar_test_tooltip"),
        ])
        let model = Model()
        model.allowed = []
        let host = Hosted(model: model, spec: windowSpec, localization: manager) { _ in Content() }
        defer { host.close() }
        let toolbar = try XCTUnwrap(host.window?.toolbar)
        toolbar.validateVisibleItems()
        let icon = try XCTUnwrap(toolbar.items.first)
        let view = try XCTUnwrap(icon.view as? NSImageView)
        XCTAssertTrue(icon.isNavigational)
        XCTAssertTrue(view.image === NSApp.applicationIconImage, "not the app's icon")
        XCTAssertEqual(view.fittingSize, NSSize(width: ToolbarBuilder.appIconSide, height: ToolbarBuilder.appIconSide))
        XCTAssertEqual(ToolbarBuilder.appIconSide, 32)
        XCTAssertNil(icon.action)
        XCTAssertNil((icon as? CommandCarrying)?.command)
        XCTAssertTrue(icon.isEnabled, "the icon is drawn dimmed")
        XCTAssertEqual(icon.label, "")
        XCTAssertFalse(view.isAccessibilityElement())
        XCTAssertFalse(toolbar.items[1].isNavigational, "a button went before the title")

        guard case .appIcon = try XCTUnwrap(ToolbarSpec.archiveWindow.items.first) else {
            return XCTFail("the archive window's toolbar does not start with the app's icon")
        }
        XCTAssertEqual(ToolbarSpec.archiveWindow.items.filter { if case .appIcon = $0 { true } else { false } }.count, 1)
    }
}

/// A window's model that records the commands and the search the toolbar sends it, and whose name is the title.
@Observable
private final class ToolbarTestModel: HostedModel {
    var name = "first.zip"
    var allowed: Set<Command> = [.extractTo, .extractHere, .extractToFolder, .testArchive]
    var performed: [Command] = []
    var searched: [String] = []
    var handlesCommands: Bool { true }
    func canPerform(_ command: Command) -> Bool { allowed.contains(command) }
    func perform(_ command: Command) { performed.append(command) }
    func search(_ text: String) { searched.append(text) }
}
