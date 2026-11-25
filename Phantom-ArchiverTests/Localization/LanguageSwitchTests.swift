import XCTest
@testable import PhantomArchiver

/// A language chosen with the flag in an archive window's toolbar applies at once: to the menus, the archive windows
/// and their flags, the Settings window and the names of the Finder Quick Actions. The tests switch the app's own
/// language, so each one puts back the language and the saved choice it found.
@MainActor
final class LanguageSwitchTests: XCTestCase {
    private var original: LocalizationManager.Language!
    private var saved: Any?

    override func setUp() {
        original = loc.current
        saved = UserDefaults.standard.object(forKey: LocalizationManager.defaultsKey)
    }

    override func tearDown() {
        loc.current = original
        UserDefaults.standard.set(saved, forKey: LocalizationManager.defaultsKey)
    }

    /// The language the app is not in.
    private var other: LocalizationManager.Language { loc.current == .tr ? .en : .tr }

    private func strings(_ language: LocalizationManager.Language) throws -> [String: String] {
        let url = try XCTUnwrap(Bundle.main.url(forResource: language.rawValue, withExtension: "json", subdirectory: "translations"))
        return try JSONDecoder().decode([String: String].self, from: Data(contentsOf: url))
    }

    private func views<T: NSView>(_ type: T.Type, in root: NSView?) -> [T] {
        guard let root else { return [] }
        return root.subviews.flatMap { child in [child].compactMap { $0 as? T } + views(type, in: child) }
    }

    func testTheFlagSwitchesTheLanguageEverywhere() throws {
        let target = other
        let text = try strings(target)
        // An empty archive window, and one with an archive open, which shows the list
        let archiveWindow = ArchiveWindow.make()
        archiveWindow.show()
        defer { archiveWindow.close() }
        let workspace = try Workspace()
        let archive = workspace.path("pack.zip")
        create(archive, workspace.sources, SevenZipBridge.CreateOptions(format: "zip"))
        let opened = ArchiveWindow.make()
        opened.show()
        defer { opened.close() }
        opened.open(archive)
        SettingsWindow.show()
        let settings = try XCTUnwrap(SettingsWindow.shown?.window)
        defer { settings.orderOut(nil) }
        XCTAssertTrue(Hosting.wakeAccessibility(of: settings), "SwiftUI built no accessibility tree")

        // The empty window's flag, pressed as AppKit sends a toolbar button's action
        let flag = try XCTUnwrap(archiveWindow.window?.toolbar?.items.last)
        XCTAssertEqual(flag.toolTip, target.displayName)
        XCTAssertTrue(NSApp.sendAction(try XCTUnwrap(flag.action), to: flag.target, from: flag))
        XCTAssertEqual(loc.current, target)
        XCTAssertEqual(UserDefaults.standard.string(forKey: LocalizationManager.defaultsKey), target.rawValue)

        // Menus
        let menus = NSApp.mainMenu?.items.compactMap { $0.submenu?.title } ?? []
        XCTAssertTrue(menus.contains(try XCTUnwrap(text["menu_file"])), "\(menus)")
        let window = try XCTUnwrap(archiveWindow.window)
        XCTAssertTrue(NSApp.windowsMenu?.items.contains { $0.target as? NSWindow === window } ?? false, "the window left the Window menu")

        // Settings window
        XCTAssertEqual(settings.title, text["prefs_title"])
        Hosting.spin(0.1)
        XCTAssertNotNil(Hosting.control(try XCTUnwrap(text["compress_solid"]), in: settings), "the Settings window kept its language")

        // Archive windows: the toolbar and both flags, the empty window's texts, and the list of the one with an archive
        XCTAssertTrue(window.toolbar?.items.map(\.label).contains(try XCTUnwrap(text["extract"])) ?? false)
        for shown in [window, try XCTUnwrap(opened.window)] {
            XCTAssertEqual(shown.toolbar?.items.last?.toolTip, target.other.displayName, "a flag kept the language it switched to")
        }
        XCTAssertTrue(Hosting.wakeAccessibility(of: window), "SwiftUI built no accessibility tree")
        let shown = try [text["status_no_archive"], text["window_empty_hint"]].map { try XCTUnwrap($0) }
        XCTAssertTrue(Hosting.eventually { Set(shown).isSubset(of: Hosting.texts(in: window)) }, "\(Hosting.texts(in: window))")
        let list = try XCTUnwrap(opened.window)
        let menuTitle = { self.views(NSOutlineView.self, in: list.contentView).first?.menu?.items.first?.title }
        XCTAssertTrue(Hosting.eventually { menuTitle() == text["open"] }, "the list kept its language")
        let outline = try XCTUnwrap(views(NSOutlineView.self, in: list.contentView).first)
        XCTAssertEqual(outline.tableColumn(withIdentifier: ArchiveOutlineController.nameCol)?.title, text["column_name"])
    }

    /// Only workflows that call this copy of the app are rewritten. The host itself never renames the real ones in
    /// ~/Library/Services: that is left to the copy in /Applications (QuickActions.ownedByThisCopy).
    func testQuickActionsThatCallThisAppTakeTheNewNames() throws {
        let workspace = try Workspace()
        let ours = try workspace.makeDirectory("ours")
        let others = try workspace.makeDirectory("others")
        QuickActions.installAll(in: ours, registerWithFinder: false)
        let before = Set(try FileManager.default.contentsOfDirectory(atPath: ours))
        let foreign = "\(others)/Phantom-Archiver: Extract Here.workflow/Contents"
        try FileManager.default.createDirectory(atPath: foreign, withIntermediateDirectories: true)
        try "open -n -a '/Applications/Elsewhere/Phantom-Archiver.app' --args --extract-here"
            .write(toFile: "\(foreign)/document.wflow", atomically: true, encoding: .utf8)

        loc.current = other
        QuickActions.relocalize(in: ours, registerWithFinder: false)
        QuickActions.relocalize(in: others, registerWithFinder: false)

        let after = Set(try FileManager.default.contentsOfDirectory(atPath: ours))
        XCTAssertEqual(after, Set(QuickActions.actions.map { "\($0.name).workflow" }))
        XCTAssertNotEqual(after, before)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: others), ["Phantom-Archiver: Extract Here.workflow"])
    }

    /// A copy whose path holds an apostrophe finds its own workflows, where the shell quoting writes it as '\'', and
    /// their names follow the language. They never matched the path as written and kept the earlier language's names.
    func testQuickActionsOfAPathWithAnApostropheTakeTheNewNames() throws {
        let workspace = try Workspace()
        let directory = try workspace.makeDirectory("Services")
        let app = "/Applications/Someone's Tools/Phantom-Archiver.app"
        QuickActions.installAll(in: directory, appPath: app, registerWithFinder: false)
        loc.current = other
        QuickActions.relocalize(in: directory, appPath: app, registerWithFinder: false)
        XCTAssertEqual(Set(try FileManager.default.contentsOfDirectory(atPath: directory)),
                       Set(QuickActions.actions.map { "\($0.name).workflow" }))
        for action in QuickActions.actions {
            let workflow = try String(contentsOfFile: "\(directory)/\(action.name).workflow/Contents/document.wflow", encoding: .utf8)
            XCTAssertTrue(workflow.contains("-a '/Applications/Someone'\\''s Tools/Phantom-Archiver.app' "), action.name)
        }
    }
}
