import AppKit
import SwiftUI
import XCTest
@testable import PhantomArchiver

/// A hosted window's AppKit toolbar, built from a ToolbarSpec, and its title and subtitle: each button and menu item
/// runs its command through the window's model and is enabled as the model allows, the search field reaches the
/// model, the texts follow the language, the button with a menu is named for VoiceOver, the flag switches the window's
/// language to the other one, and the title and subtitle follow the model. The language managers save to a suite of
/// the class's own.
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
        .menu(.extractTo, symbol: "arrow.down.circle", label: "extract", tip: "toolbar_extract_tooltip",
              items: [(.extractHere, "action_extract_here"), (.extractToFolder, "action_extract_to_folder")]),
        .command(.testArchive, symbol: "checkmark.shield", label: "toolbar_test", tip: "toolbar_test_tooltip"),
        .flexibleSpace,
        .search(label: "search_label", placeholder: "search_placeholder"),
        .language,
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

    /// The elements of `window`, its toolbar's among them, that VoiceOver reads out as `name`.
    private func elements(named name: String, in window: NSWindow) -> [AnyObject] {
        func flat(_ element: AnyObject) -> [AnyObject] {
            [element] + ((element.accessibilityChildren?() ?? nil) ?? []).flatMap { flat($0 as AnyObject) }
        }
        return flat(window).filter { ($0.accessibilityLabel?() ?? nil) == name || ($0.accessibilityTitle?() ?? nil) == name }
    }

    private func bitmap(_ image: NSImage?) throws -> NSBitmapImageRep {
        try XCTUnwrap(image?.tiffRepresentation.flatMap(NSBitmapImageRep.init(data:)))
    }

    func testTheItemsAreBuiltFromTheSpec() throws {
        let host = host(Model())
        defer { host.close() }
        let toolbar = try XCTUnwrap(host.window?.toolbar)
        XCTAssertFalse(toolbar.allowsUserCustomization)
        XCTAssertFalse(toolbar.autosavesConfiguration, "the toolbar's configuration would be saved in the user's settings")
        XCTAssertEqual(host.window?.toolbarStyle, .expanded, "the style is not the spec's")
        let items = toolbar.items
        XCTAssertEqual(items.map(\.label), [manager.t("extract"), manager.t("toolbar_test"), "", manager.t("search_label"), ""])
        XCTAssertEqual(items.map(\.toolTip), [manager.t("toolbar_extract_tooltip"), manager.t("toolbar_test_tooltip"), nil, nil, "Türkçe"])
        let menu = try XCTUnwrap(items[0] as? NSMenuToolbarItem)
        XCTAssertEqual(menu.menu.items.map(\.title), [manager.t("action_extract_here"), manager.t("action_extract_to_folder")])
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
        XCTAssertEqual(items[0].label, manager.t("extract"))
        XCTAssertEqual(items[0].image?.accessibilityDescription, manager.t("extract"), "VoiceOver kept the old name")
        XCTAssertEqual(items[1].toolTip, manager.t("toolbar_test_tooltip"))
        XCTAssertEqual((items[0] as? NSMenuToolbarItem)?.menu.items.first?.title, manager.t("action_extract_here"))
        XCTAssertEqual((items[3] as? NSSearchToolbarItem)?.searchField.placeholderString, manager.t("search_placeholder"))
        XCTAssertEqual(items.last?.toolTip, "English", "the flag kept the language it switched to")
        XCTAssertNotEqual(manager.t("action_extract_here"), LocalizationManager.preview(.en, defaults: defaults).t("action_extract_here"))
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

    /// The flag shows the language the window is not in: its flag alone, drawn as ToolbarBuilder draws that language's
    /// in a button's frame, without which AppKit draws it grey, and its name for the tip, VoiceOver and the row the
    /// overflow menu shows when the window is too narrow. That row is the flag's own, kept across a switch: the one
    /// AppKit makes takes the empty label for its title and is made anew whenever the item changes. Pressed, from the
    /// toolbar or from that row, the flag switches the window's language to that one and then shows the other; the
    /// app's language stays as it was.
    func testTheFlagSwitchesToTheOtherLanguage() throws {
        let app = loc.current
        let host = host(Model())
        host.present(.window)
        defer { host.dismiss() }
        XCTAssertFalse(Hosting.same(try bitmap(ToolbarBuilder.flag(.tr)), try bitmap(ToolbarBuilder.flag(.en))), "the flags draw alike")
        func assertShows(_ language: LocalizationManager.Language, _ message: String) throws {
            let flag = try XCTUnwrap(try items(host).last)
            XCTAssertEqual(flag.label, "", message)
            XCTAssertEqual(flag.toolTip, language.displayName, message)
            XCTAssertEqual(flag.image?.accessibilityDescription, language.displayName, message)
            XCTAssertEqual(flag.menuFormRepresentation?.title, "\(language.flag) \(language.displayName)", message)
            XCTAssertTrue(Hosting.same(try bitmap(flag.image), try bitmap(ToolbarBuilder.flag(language))), "\(message): not \(language)'s flag")
        }
        try assertShows(.tr, "in English")
        let window = try XCTUnwrap(host.window)
        XCTAssertTrue(Hosting.wakeAccessibility(of: window))
        XCTAssertEqual(elements(named: "Türkçe", in: window).compactMap { $0.accessibilityRole?() ?? nil }, [.button],
                       "VoiceOver reads no button for the language")
        let flag = try XCTUnwrap(try items(host).last)
        XCTAssertTrue(flag.isBordered, "the flag has no button's frame")
        let row = try XCTUnwrap(flag.menuFormRepresentation)
        XCTAssertTrue(NSApp.sendAction(try XCTUnwrap(flag.action), to: flag.target, from: flag))
        XCTAssertEqual(manager.current, .tr)
        try assertShows(.en, "in Turkish")
        XCTAssertTrue(flag.menuFormRepresentation === row, "the overflow menu's row is AppKit's, made anew from the empty label")
        XCTAssertTrue(NSApp.sendAction(try XCTUnwrap(row.action), to: row.target, from: row))
        XCTAssertEqual(manager.current, .en, "the overflow menu's row switched nothing")
        try assertShows(.tr, "back in English")
        XCTAssertEqual(loc.current, app)
    }

    /// A group of buttons, Back and Forward, stands before the title: each sends its command up the responder chain to
    /// the window, is enabled as the model allows when AppKit validates the toolbar, and is named in the window's
    /// language, the group too.
    func testANavigationGroupStandsBeforeTheTitleAndRunsItsCommands() throws {
        let model = Model()
        var windowSpec = WindowSpec(chrome: .appKit(title: { _ in model.name }), style: [.titled, .closable, .resizable],
                                    sizing: .resizable(min: NSSize(width: 600, height: 200), initial: NSSize(width: 900, height: 300)))
        windowSpec.toolbar = ToolbarSpec(name: "NavigationToolbar", style: .unified, items: [
            .navigation(label: "toolbar_back_forward", steps: [
                ToolbarSpec.Step(command: .goBack, symbol: "chevron.left", label: "go_back"),
                ToolbarSpec.Step(command: .goForward, symbol: "chevron.right", label: "go_forward"),
            ]),
        ])
        let host = Hosted(model: model, spec: windowSpec, localization: manager) { _ in Content() }
        host.present(.window)
        defer { host.dismiss() }
        let toolbar = try XCTUnwrap(host.window?.toolbar)
        let group = try XCTUnwrap(toolbar.items.first as? NSToolbarItemGroup)
        XCTAssertTrue(group.isNavigational, "the group does not stand before the title")
        XCTAssertEqual(group.label, manager.t("toolbar_back_forward"))
        let buttons = group.subitems
        XCTAssertEqual(buttons.map(\.label), [manager.t("go_back"), manager.t("go_forward")])
        XCTAssertEqual(buttons.map(\.toolTip), [manager.t("go_back"), manager.t("go_forward")])
        XCTAssertEqual(buttons.map { $0.image?.accessibilityDescription }, [manager.t("go_back"), manager.t("go_forward")])
        model.allowed = [.goBack]
        toolbar.validateVisibleItems()
        XCTAssertEqual(buttons.map(\.isEnabled), [true, false], "the buttons are not enabled as the model allows")
        for button in buttons {
            XCTAssertEqual(button.action, .performCommand)
            XCTAssertNil(button.target, "sent to one responder")
            host.performCommand(button)
        }
        XCTAssertEqual(model.performed, [.goBack], "a refused command ran")
        manager.current = .tr
        XCTAssertEqual(group.label, manager.t("toolbar_back_forward"))
        XCTAssertEqual(buttons.map(\.label), [manager.t("go_back"), manager.t("go_forward")])
    }

    /// A choice between commands, as List or as Columns, shows the one the model says is on whenever AppKit validates
    /// the toolbar; choosing a segment sends that segment's command to the window, which runs it if the model allows,
    /// and the choice is named in the window's language.
    func testAChoiceShowsWhatIsOnAndRunsTheCommandChosen() throws {
        let model = Model()
        model.allowed = [.viewAsList, .viewAsColumns]
        model.on = [.viewAsList]
        var windowSpec = WindowSpec(chrome: .appKit(title: { _ in model.name }), style: [.titled, .closable, .resizable],
                                    sizing: .resizable(min: NSSize(width: 600, height: 200), initial: NSSize(width: 900, height: 300)))
        windowSpec.toolbar = ToolbarSpec(name: "ChoiceToolbar", style: .unified, items: [
            .choice(label: "toolbar_view", steps: [
                ToolbarSpec.Step(command: .viewAsList, symbol: "list.bullet", label: "view_as_list"),
                ToolbarSpec.Step(command: .viewAsColumns, symbol: "rectangle.split.3x1", label: "view_as_columns"),
            ]),
        ])
        let host = Hosted(model: model, spec: windowSpec, localization: manager) { _ in Content() }
        host.present(.window)
        defer { host.dismiss() }
        let toolbar = try XCTUnwrap(host.window?.toolbar)
        let group = try XCTUnwrap(toolbar.items.first as? NSToolbarItemGroup)
        XCTAssertEqual(group.selectionMode, .selectOne)
        XCTAssertEqual(group.label, manager.t("toolbar_view"))
        XCTAssertEqual(group.subitems.map(\.label), [manager.t("view_as_list"), manager.t("view_as_columns")])
        toolbar.validateVisibleItems()
        XCTAssertEqual(group.selectedIndex, 0)
        model.on = [.viewAsColumns]
        toolbar.validateVisibleItems()
        XCTAssertEqual(group.selectedIndex, 1, "the choice does not follow the model")
        func segments(_ view: NSView) -> [NSSegmentedControl] {
            ((view as? NSSegmentedControl).map { [$0] } ?? []) + view.subviews.flatMap(segments)
        }
        let frame = try XCTUnwrap(host.window?.contentView?.superview)
        let control = try XCTUnwrap(segments(frame).first, "no segmented control in the toolbar")
        control.selectedSegment = 1
        XCTAssertTrue(control.sendAction(control.action, to: control.target))
        XCTAssertEqual(model.performed, [.viewAsColumns], "choosing a segment did not send its command")
        model.allowed = [.viewAsList]
        XCTAssertTrue(control.sendAction(control.action, to: control.target))
        XCTAssertEqual(model.performed, [.viewAsColumns], "a refused command ran")
        manager.current = .tr
        XCTAssertEqual(group.label, manager.t("toolbar_view"))
        XCTAssertEqual(group.subitems.map(\.label), [manager.t("view_as_list"), manager.t("view_as_columns")])
    }

    /// VoiceOver names the button with a menu as its label says, and a test can press it, unlike SwiftUI's.
    func testTheButtonWithAMenuIsNamedForVoiceOver() throws {
        let model = Model()
        let host = host(model)
        host.present(.window)
        defer { host.dismiss() }
        let window = try XCTUnwrap(host.window)
        XCTAssertTrue(Hosting.wakeAccessibility(of: window))
        XCTAssertFalse(elements(named: manager.t("extract"), in: window).isEmpty, "the button with a menu has no name")
    }
}

/// A window's model that records the commands and the search the toolbar sends it, and whose name is the title.
@Observable
private final class ToolbarTestModel: HostedModel {
    var name = "first.zip"
    var allowed: Set<Command> = [.extractTo, .extractHere, .extractToFolder, .testArchive]
    var performed: [Command] = []
    var searched: [String] = []
    var on: Set<Command> = []
    var handlesCommands: Bool { true }
    func canPerform(_ command: Command) -> Bool { allowed.contains(command) }
    func isOn(_ command: Command) -> Bool { on.contains(command) }
    func perform(_ command: Command) { performed.append(command) }
    func search(_ text: String) { searched.append(text) }
}
