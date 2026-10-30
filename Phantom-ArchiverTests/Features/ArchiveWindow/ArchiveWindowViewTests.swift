import AppKit
import XCTest
@testable import PhantomArchiver

/// The archive window as it is drawn, unseen, and read as VoiceOver reads it: its title, subtitle and toolbar, the
/// empty window's hint, Open and New, the status line and the text for a search that finds nothing, the info panel
/// that Info opens and closes, the list in the window's language, the list in the responder chain where Quick Look
/// looks for it, and the window let go once it has closed. The windows draw in a language manager saving to a suite of
/// the class's own; the questions get the debug answers.
@MainActor
final class ArchiveWindowViewTests: XCTestCase {
    private let suiteName = "Phantom-ArchiverTests-ArchiveWindowViewTests"
    private var defaults: UserDefaults!
    private var manager: LocalizationManager!
    private var workspace: Workspace!

    override func setUpWithError() throws {
        defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defaults.removePersistentDomain(forName: suiteName)
        manager = LocalizationManager.preview(.en, defaults: defaults)
        workspace = try Workspace()
        setDebugAnswers()
    }

    override func tearDown() {
        clearDebugAnswers()
        defaults.removePersistentDomain(forName: suiteName)
        defaults = nil
        manager = nil
        workspace = nil
    }

    /// A window up, unseen, in the class's language manager, with a ZIP of the sources open in it unless `empty`.
    private func shown(empty: Bool = false) throws -> ArchiveWindow {
        let archive = ArchiveWindow.make(localization: manager)
        addTeardownBlock { archive.close() }
        archive.show()
        if !empty {
            let path = workspace.path("pack.zip")
            create(path, workspace.sources, SevenZipBridge.CreateOptions(format: "zip"))
            archive.open(path)
            XCTAssertNotNil(archive.model.info)
        }
        XCTAssertTrue(Hosting.wakeAccessibility(of: try XCTUnwrap(archive.window)), "SwiftUI built no accessibility tree")
        return archive
    }

    private func texts(_ archive: ArchiveWindow) -> [String] {
        archive.window.map(Hosting.texts(in:)) ?? []
    }

    /// Whether the window comes to read `text` within a few turns of the run loop, or with `shows` false, stops reading it.
    private func reads(_ text: String, in archive: ArchiveWindow, _ shows: Bool = true) -> Bool {
        Hosting.eventually { self.texts(archive).contains(text) == shows }
    }

    private func toolbarItem(_ command: Command, of archive: ArchiveWindow) throws -> NSToolbarItem {
        try XCTUnwrap(archive.window?.toolbar?.items.first { Command(sender: $0) == command }, command.rawValue)
    }

    func testTheWindowComesUpAsDecided() throws {
        let archive = try shown(empty: true)
        let window = try XCTUnwrap(archive.window)
        XCTAssertEqual(window.title, AppInfo.name)
        XCTAssertEqual(window.subtitle, "")
        XCTAssertEqual(window.toolbarStyle, .unified, "the toolbar is not beside the title")
        let labels = ["toolbar_back_forward", "extract", "toolbar_test", "toolbar_info", "action_close_archive", "search_label"]
        XCTAssertEqual(window.toolbar?.items.map(\.label), labels.map { manager.t($0) } + [""],
                       "the flag comes last, beside the search field")
        XCTAssertEqual(window.toolbar?.items.last?.toolTip, manager.current.other.displayName)
        XCTAssertFalse(archive.showsInspector, "the info panel came up open")

        let path = workspace.path("pack.zip")
        create(path, workspace.sources, SevenZipBridge.CreateOptions(format: "zip"))
        archive.open(path)
        XCTAssertTrue(Hosting.eventually { window.title == "pack.zip" }, window.title)
        XCTAssertTrue(Hosting.eventually { window.subtitle == self.workspace.root.lastPathComponent }, window.subtitle)
        XCTAssertEqual(window.representedURL, URL(fileURLWithPath: path))
    }

    /// The empty window reads its hint and status, and its Open and New ask for files as the File menu does, once their
    /// press has returned: a window run modally while SwiftUI's press is still running took no clicks, the Create
    /// Archive that New brought up among them.
    func testTheEmptyWindowOffersOpenAndNew() throws {
        let archive = try shown(empty: true)
        let window = try XCTUnwrap(archive.window)
        XCTAssertTrue(reads(manager.t("window_empty_hint"), in: archive), "\(texts(archive))")
        XCTAssertTrue(reads(manager.t("status_no_archive"), in: archive), "\(texts(archive))")
        let panels = [("action_open_archive", "panel_open_archive_title"), ("window_empty_new_archive", "panel_compress_message")]
        for (button, panel) in panels {
            let pressed = printed { XCTAssertTrue(Hosting.press(manager.t(button), in: window, settling: false), button) }
            XCTAssertFalse(pressed.contains("choose"), "\(button) asked before its press returned: \(pressed)")
            let asked = printed { XCTAssertTrue(Hosting.drainLater(), button) }
            XCTAssertTrue(asked.contains("choose \(loc.t(panel))"), asked)
        }
    }

    /// The status line reads what the model says, a search typed in the toolbar's field included, without the spaces
    /// around it; a search that finds nothing says so over the empty list until it is cleared.
    func testTheStatusLineAndASearchThatFindsNothing() throws {
        let archive = try shown()
        XCTAssertTrue(reads(archive.model.status(manager), in: archive), "\(texts(archive))")
        let field = try XCTUnwrap(archive.window?.toolbar?.items.compactMap { $0 as? NSSearchToolbarItem }.first).searchField
        let nothing = manager.t("search_no_matches", "zzz")
        XCTAssertFalse(texts(archive).contains(nothing))
        field.stringValue = " zzz "
        XCTAssertTrue(field.sendAction(field.action, to: field.target))
        XCTAssertTrue(reads(nothing, in: archive), "\(texts(archive))")
        XCTAssertTrue(reads(manager.t("status_matches", 0) + "   •   ZIP", in: archive), "\(texts(archive))")
        field.stringValue = ""
        XCTAssertTrue(field.sendAction(field.action, to: field.target))
        XCTAssertTrue(reads(nothing, in: archive, false), "\(texts(archive))")
    }

    /// Info on the toolbar opens the panel with the archive's facts, the selection's below them as it changes, and
    /// closes it, at once after opening too: SwiftUI's inspector, used first, reopened itself when it was closed within
    /// 0.3 s of opening.
    func testInfoOpensAndClosesThePanel() throws {
        let archive = try shown()
        let host = try XCTUnwrap(archive.host)
        let location = manager.t("inspector_location")
        XCTAssertFalse(texts(archive).contains(location), "the panel came up open")
        host.performCommand(try toolbarItem(.showInfo, of: archive))
        XCTAssertTrue(reads(location, in: archive), "\(texts(archive))")
        XCTAssertTrue(reads(try XCTUnwrap(archive.model.location), in: archive), "\(texts(archive))")
        let outline = archive.list.outline
        let row = try XCTUnwrap((0..<outline.numberOfRows).first { (outline.item(atRow: $0) as? Node)?.name == "a.txt" })
        outline.selectRowIndexes(IndexSet(integer: row), byExtendingSelection: false)
        XCTAssertTrue(reads(manager.t("inspector_modified"), in: archive), "the selection's facts are not shown: \(texts(archive))")
        host.performCommand(try toolbarItem(.showInfo, of: archive))
        XCTAssertTrue(reads(location, in: archive, false), "\(texts(archive))")
        host.performCommand(try toolbarItem(.showInfo, of: archive))
        host.performCommand(try toolbarItem(.showInfo, of: archive))
        Hosting.spin(0.6)
        XCTAssertFalse(archive.showsInspector, "the panel reopened itself")
        XCTAssertFalse(texts(archive).contains(location), "\(texts(archive))")
    }

    /// The window keeps room for the list, and for the info panel beside it while it is open: AppKit is given the least
    /// size the content needs, and a window narrower than that grows when the panel opens.
    func testTheWindowKeepsRoomForTheListAndThePanel() throws {
        let archive = try shown()
        let window = try XCTUnwrap(archive.window)
        // 560 × 300 pt for the list, as decided, and 260 pt for the panel beside it, a 1 pt line between
        let list = CGSize(width: 560, height: 300)
        XCTAssertTrue(Hosting.eventually { window.contentMinSize.width == list.width }, "\(window.contentMinSize)")
        XCTAssertGreaterThanOrEqual(window.contentMinSize.height, list.height)
        window.setContentSize(NSSize(width: list.width + 40, height: 400))
        archive.showsInspector = true
        let withPanel: CGFloat = 821
        XCTAssertTrue(Hosting.eventually { window.contentMinSize.width == withPanel }, "\(window.contentMinSize)")
        XCTAssertTrue(Hosting.eventually { window.contentLayoutRect.width >= withPanel }, "the window did not grow: \(window.contentLayoutRect)")
        XCTAssertGreaterThanOrEqual(archive.list.view.frame.width, list.width, "the list was squeezed")
        archive.showsInspector = false
        XCTAssertTrue(Hosting.eventually { window.contentMinSize.width == list.width }, "\(window.contentMinSize)")
    }

    /// Close on the toolbar lets go of the archive and brings the window back as it came up: no title or subtitle of
    /// the archive's, no proxy icon, the hint, an empty search field, the panel closed and Info refused. The window
    /// stays.
    func testClosingTheArchiveEmptiesTheWindow() throws {
        let archive = try shown()
        let host = try XCTUnwrap(archive.host)
        let window = try XCTUnwrap(archive.window)
        let field = try XCTUnwrap(window.toolbar?.items.compactMap { $0 as? NSSearchToolbarItem }.first).searchField
        field.stringValue = "a"
        XCTAssertTrue(field.sendAction(field.action, to: field.target))
        archive.showsInspector = true
        let close = try toolbarItem(.closeArchive, of: archive)
        XCTAssertTrue(host.validateToolbarItem(close))
        host.performCommand(close)
        XCTAssertNil(archive.model.info)
        XCTAssertNil(archive.model.archivePath)
        XCTAssertFalse(archive.showsInspector, "the panel stayed open")
        XCTAssertEqual(field.stringValue, "", "the search field kept its text")
        XCTAssertEqual(archive.model.filterText, "")
        XCTAssertNil(window.representedURL)
        XCTAssertTrue(Hosting.eventually { window.title == AppInfo.name && window.subtitle == "" }, "\(window.title) \(window.subtitle)")
        XCTAssertTrue(reads(manager.t("window_empty_hint"), in: archive), "\(texts(archive))")
        XCTAssertFalse(host.validateToolbarItem(close), "Close with no archive")
        XCTAssertFalse(host.validateToolbarItem(try toolbarItem(.showInfo, of: archive)), "Info with no archive")
        XCTAssertTrue(window.isVisible, "the window went")
    }

    /// The list's columns and context menu follow the language the window is drawn in.
    func testTheListFollowsTheWindowsLanguage() throws {
        let archive = try shown()
        let outline = archive.list.outline
        let english = LocalizationManager.preview(.en, defaults: defaults), turkish = LocalizationManager.preview(.tr, defaults: defaults)
        XCTAssertEqual(outline.tableColumn(withIdentifier: ArchiveOutlineController.nameCol)?.title, english.t("column_name"))
        XCTAssertEqual(outline.menu?.items.first?.title, english.t("open"))
        manager.current = .tr
        XCTAssertTrue(Hosting.eventually {
            outline.tableColumn(withIdentifier: ArchiveOutlineController.nameCol)?.title == turkish.t("column_name")
        })
        XCTAssertEqual(outline.menu?.items.first?.title, turkish.t("open"))
        XCTAssertNotEqual(english.t("column_name"), turkish.t("column_name"))
    }

    /// Quick Look asks the responder chain for its controller from the list up: the list's controller is in it and
    /// takes the panel. The panel itself is never opened.
    func testQuickLookFindsTheListsControllerInTheResponderChain() throws {
        let archive = try shown()
        var chain: [NSResponder] = []
        var responder: NSResponder? = archive.list.outline
        while let current = responder {
            chain.append(current)
            responder = current.nextResponder
        }
        XCTAssertTrue(chain.contains { $0 === archive.list }, "\(chain.map { type(of: $0) })")
        XCTAssertTrue(chain.contains { $0 === archive.window }, "the list is not in the window")
        XCTAssertTrue(archive.list.acceptsPreviewPanelControl(nil))
    }

    /// A window that has closed lets go of its model and its controller: the two hold each other while it is open.
    func testAClosedWindowLetsGo() throws {
        weak var closedArchive: ArchiveWindow?
        weak var closedHost: ArchiveWindow.Host?
        // In pools of their own: the test's own pool would keep what AppKit autoreleases until the test ends
        autoreleasepool {
            // Not through shown(), whose teardown keeps the window to close it
            let archive = ArchiveWindow.make(localization: manager)
            archive.show()
            let path = workspace.path("pack.zip")
            create(path, workspace.sources, SevenZipBridge.CreateOptions(format: "zip"))
            archive.open(path)
            XCTAssertNotNil(archive.model.info)
            closedArchive = archive
            closedHost = archive.host
            archive.close()
        }
        for _ in 0..<20 where closedArchive != nil || closedHost != nil {
            autoreleasepool { RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.05)) }
        }
        XCTAssertTrue(closedArchive == nil && closedHost == nil,
                      "kept: \(closedArchive.map { _ in "the window's model " } ?? "")\(closedHost.map { _ in "its controller" } ?? "")")
    }
}
