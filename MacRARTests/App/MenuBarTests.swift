import XCTest
@testable import MacRAR

/// The menu bar and the archive window's context menu as MenuBarTable writes them out, in both languages: every item
/// in order, its title from the translations, its key and modifiers, and the menus AppKit is told about. The tests
/// switch the app's own language, so each one puts back the language and the saved choice it found.
final class MenuBarTests: XCTestCase {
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

    /// The language the app is in first, then the other one, which the menus are built again for.
    private var languages: [LocalizationManager.Language] { [loc.current, loc.current == .tr ? .en : .tr] }

    private func strings(_ language: LocalizationManager.Language) throws -> [String: String] {
        let url = try XCTUnwrap(Bundle.main.url(forResource: language.rawValue, withExtension: "json", subdirectory: "translations"))
        return try JSONDecoder().decode([String: String].self, from: Data(contentsOf: url))
    }

    func testEveryMenuHasItsItemsInOrderWithTheirKeysInBothLanguages() throws {
        for language in languages {
            loc.current = language
            let text = try strings(language)
            let menus = try XCTUnwrap(NSApp.mainMenu).items.map(\.submenu)
            XCTAssertEqual(menus.count, MenuBarTable.menus.count, "\(language)")
            for (expected, menu) in zip(MenuBarTable.menus, menus) {
                let menu = try XCTUnwrap(menu, "\(language)")
                if let titleKey = expected.titleKey {
                    XCTAssertEqual(menu.title, text[titleKey], "\(language)")
                }
                assertInOrder(expected.rows, in: menu, text: text, appName: AppInfo.name, "\(language) \(menu.title)")
            }
        }
    }

    func testTheWindowAndHelpMenusAndOpenRecentAreWired() throws {
        for language in languages {
            loc.current = language
            let items = try XCTUnwrap(NSApp.mainMenu?.items)
            guard items.count == MenuBarTable.menus.count else { return XCTFail("\(language): \(items.count) menus") }
            XCTAssertTrue(NSApp.windowsMenu === items[4].submenu, "\(language): AppKit is not told the Window menu")
            XCTAssertTrue(NSApp.helpMenu === items[5].submenu, "\(language): AppKit is not told the Help menu")
            let recent = try XCTUnwrap(items[1].submenu?.items.first { $0.title == loc.t("menu_open_recent") }?.submenu)
            XCTAssertTrue(recent.delegate === AppDelegate.shared, "\(language): Open Recent is not filled")
        }
    }

    func testTheArchiveWindowsContextMenuInBothLanguages() throws {
        let controller = ArchiveWindowController()
        for language in languages {
            loc.current = language
            let menu = try XCTUnwrap(controller.outline.menu, "\(language)")
            assertInOrder(MenuBarTable.contextMenu, in: menu, text: try strings(language), appName: AppInfo.name,
                          exactly: true, "\(language) context menu")
        }
    }
}
