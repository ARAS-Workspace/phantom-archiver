import AppKit
import XCTest
@testable import PhantomArchiver

/// The archive window as it is drawn, unseen, and read as VoiceOver reads it: its title, subtitle and toolbar, the
/// empty window's hint, Open and New, the status line and the text for a search that finds nothing, the preview
/// panel that Preview opens and closes, the list in the window's language, the list in the responder chain where Quick Look
/// looks for it, and the window let go once it has closed. The windows draw in a language manager saving to a suite of
/// the class's own; the questions get the debug answers.
@MainActor
final class ArchiveWindowViewTests: XCTestCase {
    private let suiteName = "Phantom-ArchiverTests-ArchiveWindowViewTests"
    private var defaults: UserDefaults!
    private var manager: LocalizationManager!
    var workspace: Workspace!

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

    /// A window up, unseen, in the class's language manager and routed through the app, with a ZIP of the sources open in
    /// it unless `empty`.
    func shown(empty: Bool = false) throws -> ArchiveWindow {
        let archive = ArchiveWindow.make(localization: manager, router: AppDelegate.shared)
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
        XCTAssertEqual(window.toolbar?.displayMode, .iconOnly, "the toolbar shows its labels")
        let labels = ["toolbar_back_forward", "extract", "toolbar_test", "toolbar_preview", "action_close_archive", "search_label"]
        XCTAssertEqual(window.toolbar?.items.map(\.label), labels.map { manager.t($0) }, "the language is chosen in Settings")
        XCTAssertTrue(window.toolbar?.items.last is NSSearchToolbarItem, "the search field does not come last")
        XCTAssertFalse(archive.showsPreview, "the preview panel came up open")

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

    /// The path bar, as VoiceOver reads it: each component's name, a component that cannot be pressed marked "(text)".
    private func path(_ archive: ArchiveWindow) -> [String] {
        pathElements(archive).map { element in
            (element.accessibilityRole?() ?? nil) == .button ? (element.accessibilityLabel?() ?? nil) ?? "" : "\(value(of: element)) (text)"
        }
    }

    /// Every accessibility element of the window's content, depth first.
    private func elements(_ archive: ArchiveWindow) -> [AnyObject] {
        func flat(_ element: AnyObject) -> [AnyObject] {
            [element] + ((element.accessibilityChildren?() ?? nil) ?? []).flatMap { flat($0 as AnyObject) }
        }
        return archive.window?.contentView.map(flat) ?? []
    }

    /// The path bar's buttons and texts, in order; empty when the window has no path bar.
    private func pathElements(_ archive: ArchiveWindow) -> [AnyObject] {
        func components(_ element: AnyObject) -> [AnyObject] {
            let role = element.accessibilityRole?() ?? nil
            if role == .button || role == .staticText { return [element] }
            return ((element.accessibilityChildren?() ?? nil) ?? []).flatMap { components($0 as AnyObject) }
        }
        guard let bar = elements(archive).first(where: { ($0.accessibilityLabel?() ?? nil) == manager.t("path_bar") }) else { return [] }
        return ((bar.accessibilityChildren?() ?? nil) ?? []).flatMap { components($0 as AnyObject) }
    }

    private func value(of element: AnyObject) -> String {
        (element as? NSObject)?.value(forKey: "accessibilityValue").map { "\($0)" } ?? ""
    }

    /// The path bar's icons, left to right: the image views outside the list.
    private func pathIcons(_ archive: ArchiveWindow) throws -> [NSImageView] {
        func views(_ view: NSView) -> [NSImageView] { ((view as? NSImageView).map { [$0] } ?? []) + view.subviews.flatMap(views) }
        let content = try XCTUnwrap(archive.window?.contentView)
        return views(content).filter { !$0.isDescendant(of: archive.list.view) && $0.image != nil }
            .sorted { $0.convert(NSPoint.zero, to: nil).x < $1.convert(NSPoint.zero, to: nil).x }
    }

    /// Selects the row of the list that shows `name`.
    private func select(_ name: String, in archive: ArchiveWindow) throws {
        let outline = archive.list.outline
        let row = try XCTUnwrap((0..<outline.numberOfRows).first { (outline.item(atRow: $0) as? Node)?.name == name }, name)
        outline.selectRowIndexes(IndexSet(integer: row), byExtendingSelection: false)
    }

    /// Where the path bar's components and the status text `status` are laid out, in screen coordinates; nil until
    /// both are.
    private func frames(_ archive: ArchiveWindow, reading status: String) -> (path: CGRect, status: CGRect)? {
        let parts = pathElements(archive)
        guard let first = parts.first?.accessibilityFrame?(), let last = parts.last?.accessibilityFrame?(),
              let text = elements(archive).first(where: { ($0.accessibilityRole?() ?? nil) == .staticText && value(of: $0) == status })?
                  .accessibilityFrame?()
        else { return nil }
        return (first.union(last), text)
    }

    /// The bar under the list shows the path on the left and the status at the right edge, the empty window the status
    /// alone; in a window too narrow for both the path gives way and the status keeps its width, a status longer than
    /// half the bar too (a solid 7z with encrypted headers says so), as far as the path's icons and arrows let it: at
    /// 560 pt a path of four components takes 218 pt at the least.
    func testThePathBarStandsBesideTheStatus() throws {
        let empty = try shown(empty: true)
        XCTAssertTrue(reads(manager.t("status_no_archive"), in: empty), "\(texts(empty))")
        XCTAssertEqual(path(empty), [], "the empty window has a path")
        let long = "A folder with a long name that the path bar has to shorten, as long as this one is"
        _ = try workspace.makeDirectory(long)
        for name in ["note.txt", "more.txt"] { try Data("x".utf8).write(to: workspace.url("\(long)/\(name)")) }
        let archivePath = workspace.path("deep.7z")
        create(archivePath, [workspace.path(long)],
               SevenZipBridge.CreateOptions(format: "7z", solid: 1, password: "pw", encryptHeaders: true))
        let archive = try shown(empty: true)
        withEnvironment([.password: "pw"]) { archive.open(archivePath) }
        XCTAssertNotNil(archive.model.info, "the archive did not open")
        let window = try XCTUnwrap(archive.window)
        let top = archive.model.status(manager)
        XCTAssertTrue(Hosting.eventually { self.path(archive) == ["deep.7z"] && self.frames(archive, reading: top) != nil },
                      "\(path(archive))")
        let short = try XCTUnwrap(frames(archive, reading: top))
        XCTAssertLessThanOrEqual(window.frame.maxX - short.status.maxX, 12, "the status is not on the right beside a short path")
        archive.enter(try XCTUnwrap(archive.model.node(at: long)))
        try select("note.txt", in: archive)
        let status = archive.model.status(manager)
        XCTAssertTrue(Hosting.eventually { self.path(archive).last == "note.txt (text)" }, "\(path(archive))")
        let ideal = (status as NSString).size(withAttributes: [.font: NSFont.systemFont(ofSize: 11)]).width
        // At 560 pt the bar has 560 - 2 × 10 pt of margins - 12 pt between the two; half of it would be the status's share
        XCTAssertGreaterThan(ideal, (560 - 20 - 12) / 2 + 20, "the status is too short to need its width kept: \(status)")
        for width: CGFloat in [900, 560] {
            window.setContentSize(NSSize(width: width, height: 420))
            XCTAssertTrue(Hosting.eventually { (self.frames(archive, reading: status)?.status.width ?? 0) >= ideal - 1 },
                          "the status gave way at \(width) pt: \(String(describing: frames(archive, reading: status))) < \(ideal)")
            let laid = try XCTUnwrap(frames(archive, reading: status))
            XCTAssertLessThanOrEqual(laid.path.maxX, laid.status.minX, "the path ran into the status at \(width) pt")
            XCTAssertLessThanOrEqual(window.frame.maxX - laid.status.maxX, 12, "the status is not on the right at \(width) pt")
        }
    }

    /// A folder in the path bar, the archive's top among them, is pressed to go there as Open goes into a folder, Back
    /// returning; the selection's own component is a folder's button and a file's text.
    func testThePathBarGoesWhereItIsPressed() throws {
        let archive = try shown()
        let name = (archive.model.archivePath.map { ($0 as NSString).lastPathComponent }) ?? ""
        XCTAssertTrue(Hosting.eventually { self.path(archive) == [name] }, "\(path(archive))")
        archive.enter(try XCTUnwrap(archive.model.node(at: "sub")))
        try select("b.bin", in: archive)
        XCTAssertTrue(Hosting.eventually { self.path(archive) == [name, "sub", "b.bin (text)"] }, "\(path(archive))")
        let icons = try pathIcons(archive)
        XCTAssertEqual(icons.map(\.contentTintColor), [TypeIcon.kind(named: name).color, nil, TypeIcon.kind(named: "b.bin").color],
                       "the path's icons are not the list's")
        XCTAssertTrue(icons.first?.image === TypeIcon.icon(named: name).image)
        XCTAssertFalse(try XCTUnwrap(icons[1].image).isTemplate, "a folder got a symbol")
        XCTAssertEqual(pathElements(archive).first?.accessibilityPerformPress?(), true)
        XCTAssertTrue(Hosting.eventually { archive.model.folder.path == "" }, "the top was not gone to")
        XCTAssertEqual(archive.model.back, ["", "sub"])
        XCTAssertTrue(Hosting.eventually { self.path(archive) == [name, "sub"] }, "the folder left is not selected: \(path(archive))")
        XCTAssertEqual(pathElements(archive).last?.accessibilityPerformPress?(), true)
        XCTAssertTrue(Hosting.eventually { archive.model.folder.path == "sub" }, "the selected folder was not gone into")
    }

    /// Preview on the toolbar opens the panel with the archive's facts, the selection's in their place as it changes, as
    /// Finder's preview shows one subject, and closes it, at once after opening too: SwiftUI's inspector, used first,
    /// reopened itself when it was closed within 0.3 s of opening.
    func testThePreviewButtonOpensAndClosesThePanel() throws {
        let archive = try shown()
        let host = try XCTUnwrap(archive.host)
        let location = manager.t("inspector_location")
        XCTAssertFalse(texts(archive).contains(location), "the panel came up open")
        host.performCommand(try toolbarItem(.showPreview, of: archive))
        XCTAssertTrue(reads(location, in: archive), "\(texts(archive))")
        XCTAssertTrue(reads(try XCTUnwrap(archive.model.location), in: archive), "\(texts(archive))")
        let outline = archive.list.outline
        let row = try XCTUnwrap((0..<outline.numberOfRows).first { (outline.item(atRow: $0) as? Node)?.name == "a.txt" })
        let window = try XCTUnwrap(archive.window)
        func icon() -> NSImage? {
            func flat(_ view: NSView) -> [NSView] { [view] + view.subviews.flatMap(flat) }
            let views = flat(window.contentView ?? NSView()).compactMap { $0 as? NSImageView }
            return views.first { $0.frame.size == CGSize(width: 64, height: 64) }?.image
        }
        let archiveIcon = try XCTUnwrap(icon(), "the panel shows no icon")
        XCTAssertEqual(archiveIcon.size, NSSize(width: 64, height: 64), "the panel draws a smaller icon scaled up")
        outline.selectRowIndexes(IndexSet(integer: row), byExtendingSelection: false)
        XCTAssertTrue(reads(manager.t("inspector_modified"), in: archive), "the selection's facts are not shown: \(texts(archive))")
        XCTAssertTrue(reads(location, in: archive, false), "the archive's facts stayed beside the selection's: \(texts(archive))")
        XCTAssertTrue(Hosting.eventually { icon().map { $0 !== archiveIcon } ?? false }, "the icon stayed the archive's")
        let folder = try XCTUnwrap((0..<outline.numberOfRows).first { (outline.item(atRow: $0) as? Node)?.name == "sub" })
        outline.selectRowIndexes(IndexSet(integer: folder), byExtendingSelection: false)
        XCTAssertTrue(Hosting.eventually { icon() === SystemIcons.icon(for: .folder, side: 64) }, "the panel draws no folder at its size")
        outline.deselectAll(nil)
        XCTAssertTrue(reads(location, in: archive), "the archive's facts did not come back: \(texts(archive))")
        host.performCommand(try toolbarItem(.showPreview, of: archive))
        XCTAssertTrue(reads(location, in: archive, false), "\(texts(archive))")
        host.performCommand(try toolbarItem(.showPreview, of: archive))
        host.performCommand(try toolbarItem(.showPreview, of: archive))
        Hosting.spin(0.6)
        XCTAssertFalse(archive.showsPreview, "the panel reopened itself")
        XCTAssertFalse(texts(archive).contains(location), "\(texts(archive))")
    }

    /// The panel's buttons extract its subject, as the Quick Actions under Finder's preview act on its: the archive with
    /// nothing selected, the selection once there is one; each asks where only once its press has returned, as a modal
    /// window run inside SwiftUI's press takes no clicks.
    func testThePanelsButtonsExtractItsSubject() throws {
        let archive = try shown()
        let window = try XCTUnwrap(archive.window)
        archive.showsPreview = true
        XCTAssertTrue(reads(manager.t("inspector_location"), in: archive), "\(texts(archive))")
        func press(_ button: String, asking panel: String) {
            let pressed = printed { XCTAssertTrue(Hosting.press(manager.t(button), in: window, settling: false), button) }
            XCTAssertFalse(pressed.contains("choose"), "\(button) asked before its press returned: \(pressed)")
            let asked = printed { XCTAssertTrue(Hosting.drainLater(), button) }
            XCTAssertTrue(asked.contains("choose \(loc.t(panel))"), "\(button): \(asked)")
        }
        press("action_extract_to", asking: "panel_extract_destination")
        let outline = archive.list.outline
        let row = try XCTUnwrap((0..<outline.numberOfRows).first { (outline.item(atRow: $0) as? Node)?.name == "a.txt" })
        outline.selectRowIndexes(IndexSet(integer: row), byExtendingSelection: false)
        XCTAssertTrue(reads(manager.t("inspector_modified"), in: archive), "\(texts(archive))")
        press("action_extract_selected_to", asking: "panel_extract_selected_destination")
    }

    /// The window keeps room for the list, and for the preview panel beside it while it is open: AppKit is given the least
    /// size the content needs, and a window narrower than that grows when the panel opens.
    func testTheWindowKeepsRoomForTheListAndThePanel() throws {
        let archive = try shown()
        let window = try XCTUnwrap(archive.window)
        // 560 × 300 pt for the list, as decided, and 260 pt for the panel beside it, a 1 pt line between
        let list = CGSize(width: 560, height: 300)
        XCTAssertTrue(Hosting.eventually { window.contentMinSize.width == list.width }, "\(window.contentMinSize)")
        XCTAssertGreaterThanOrEqual(window.contentMinSize.height, list.height)
        window.setContentSize(NSSize(width: list.width + 40, height: 400))
        archive.showsPreview = true
        let withPanel: CGFloat = 821
        XCTAssertTrue(Hosting.eventually { window.contentMinSize.width == withPanel }, "\(window.contentMinSize)")
        XCTAssertTrue(Hosting.eventually { window.contentLayoutRect.width >= withPanel }, "the window did not grow: \(window.contentLayoutRect)")
        XCTAssertGreaterThanOrEqual(archive.list.view.frame.width, list.width, "the list was squeezed")
        archive.showsPreview = false
        XCTAssertTrue(Hosting.eventually { window.contentMinSize.width == list.width }, "\(window.contentMinSize)")
    }

    /// The preview takes the width it is dragged to, between 200 and 600 pt and no wider than leaves the list its least
    /// width, as Finder's preview pane is dragged; the window keeps room for both.
    func testThePreviewTakesTheWidthItIsDraggedTo() throws {
        let archive = try shown()
        let window = try XCTUnwrap(archive.window)
        window.setContentSize(NSSize(width: 1000, height: 400))
        archive.showsPreview = true
        XCTAssertEqual(archive.previewWidth, 260)
        archive.resizePreview(to: 300)
        XCTAssertEqual(archive.previewWidth, 300)
        XCTAssertTrue(Hosting.eventually { window.contentMinSize.width == 560 + 1 + 300 }, "\(window.contentMinSize)")
        XCTAssertTrue(Hosting.eventually { abs(archive.list.view.frame.width - (window.contentLayoutRect.width - 1 - 300)) < 1 },
                      "the panel is not 300 pt wide: \(archive.list.view.frame.width) of \(window.contentLayoutRect.width)")
        archive.resizePreview(to: 100)
        XCTAssertEqual(archive.previewWidth, 200, "narrower than the least width")
        archive.resizePreview(to: 900)
        XCTAssertEqual(archive.previewWidth, 1000 - 561, "wider than leaves the list its room")
        window.setContentSize(NSSize(width: 1400, height: 400))
        archive.resizePreview(to: 900)
        XCTAssertEqual(archive.previewWidth, 600, "wider than the greatest width")
    }

    /// The width dragged to is kept for the windows opened after it, but not by a test run, which leaves the user's
    /// settings as they were.
    func testThePreviewsWidthIsRememberedOutsideATestRun() throws {
        XCTAssertNil(ArchiveWindow.previewWidthStore, "a test run keeps the width")
        let before = Prefs.defaults.object(forKey: ArchiveWindow.previewWidthKey) as? Double
        let archive = try shown()
        try XCTUnwrap(archive.window).setContentSize(NSSize(width: 1200, height: 400))
        archive.showsPreview = true
        archive.resizePreview(to: 320)
        archive.keepPreviewWidth()
        XCTAssertEqual(Prefs.defaults.object(forKey: ArchiveWindow.previewWidthKey) as? Double, before, "a test run wrote the width")
        let suiteName = "Phantom-ArchiverTests-ArchiveWindowViewTests-PreviewWidth"
        let suite = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer {
            suite.removePersistentDomain(forName: suiteName)
            ArchiveWindow.previewWidthStore = nil
        }
        ArchiveWindow.previewWidthStore = suite
        archive.resizePreview(to: 340)
        archive.keepPreviewWidth()
        XCTAssertEqual(suite.double(forKey: ArchiveWindow.previewWidthKey), 340)
        let next = ArchiveWindow.make(localization: manager)
        defer { next.close() }
        XCTAssertEqual(next.previewWidth, 340, "a new window did not open with the width kept")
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
        archive.showsPreview = true
        let close = try toolbarItem(.closeArchive, of: archive)
        XCTAssertTrue(host.validateToolbarItem(close))
        host.performCommand(close)
        XCTAssertNil(archive.model.info)
        XCTAssertNil(archive.model.archivePath)
        XCTAssertFalse(archive.showsPreview, "the panel stayed open")
        XCTAssertEqual(field.stringValue, "", "the search field kept its text")
        XCTAssertEqual(archive.model.filterText, "")
        XCTAssertNil(window.representedURL)
        XCTAssertTrue(Hosting.eventually { window.title == AppInfo.name && window.subtitle == "" }, "\(window.title) \(window.subtitle)")
        XCTAssertTrue(reads(manager.t("window_empty_hint"), in: archive), "\(texts(archive))")
        XCTAssertFalse(host.validateToolbarItem(close), "Close with no archive")
        XCTAssertFalse(host.validateToolbarItem(try toolbarItem(.showPreview, of: archive)), "Info with no archive")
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
        XCTAssertEqual(outline.headerView?.menu?.items.first?.title, turkish.t("column_encrypted"))
        XCTAssertNotEqual(english.t("column_name"), turkish.t("column_name"))
    }

    /// Find (⌘F, Edit ▸ Find) puts the toolbar's search field in front of the keyboard, as Finder's does, whatever the
    /// window shows: the filter could only be reached with a click.
    func testFindTypesIntoTheSearchField() throws {
        let archive = try shown()
        let window = try XCTUnwrap(archive.window)
        let search = try XCTUnwrap(window.toolbar?.items.compactMap { $0 as? NSSearchToolbarItem }.first)
        XCTAssertTrue(archive.canPerform(.find))
        archive.perform(.find)
        XCTAssertTrue(Hosting.eventually { (window.firstResponder as? NSText)?.delegate === search.searchField },
                      "\(String(describing: window.firstResponder))")
    }

    /// A window that has closed lets go of its model and its controller: the two hold each other while it is open. The
    /// controller goes once what the window handed to MainLoop.later has run, and AppKit and SwiftUI let go later
    /// still: a fixed second was once not enough in a full run.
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
        XCTAssertTrue(Hosting.drainLater())
        XCTAssertTrue(Hosting.released { closedArchive == nil && closedHost == nil },
                      "kept: \(closedArchive.map { _ in "the window's model " } ?? "")\(closedHost.map { _ in "its controller" } ?? "")")
    }
}
