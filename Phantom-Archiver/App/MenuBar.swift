import AppKit

/// @witness MenuBarTests
final class MenuBar: NSObject {
    struct Menus {
        let main: NSMenu
        let windows: NSMenu?
        let help: NSMenu?
        let services: NSMenu?
    }

    private let loc: LocalizationManager
    private let app: NSApplication?
    private weak var appTarget: CommandResponder?
    private weak var recent: NSMenuDelegate?
    private(set) var menus: Menus?
    private var services: NSMenu?

    init(loc: LocalizationManager, app: NSApplication?, appTarget: CommandResponder?, recent: NSMenuDelegate?) {
        self.loc = loc
        self.app = app
        self.appTarget = appTarget
        self.recent = recent
    }

    func install() {
        render()
        NotificationCenter.default.addObserver(
            self, selector: #selector(languageDidChange), name: LocalizationManager.didChange, object: loc)
    }

    @objc private func languageDidChange() { render() }

    private func render() {
        services?.supermenu?.items.first { $0.submenu === services }?.submenu = nil
        let rendered = Self.render(MenuSpec(loc: loc), appTarget: appTarget, recent: recent, services: services)
        services = rendered.services
        menus = rendered
        guard let app else { return }
        app.windowsMenu = rendered.windows
        app.helpMenu = rendered.help
        app.servicesMenu = rendered.services
        app.mainMenu = rendered.main
    }

    /// @witness MenuBarTests.testTheWindowHelpAndServicesMenusAndOpenRecentAreWired
    /// @witness MenuBarTests.testTheMenuBarRendersAgainWhenItsLanguageChanges
    static func render(_ spec: MenuSpec, appTarget: CommandResponder?, recent: NSMenuDelegate?, services kept: NSMenu? = nil) -> Menus {
        let main = NSMenu()
        var windows: NSMenu?, help: NSMenu?, services: NSMenu?
        for menu in spec.menus {
            let rendered = MenuSpec.menu(menu.title, menu.items, appTarget: appTarget, recent: recent, services: kept)
            for (item, renderedItem) in zip(menu.items, rendered.items) {
                if case .submenu(.services, _) = item { services = renderedItem.submenu }
            }
            let item = NSMenuItem()
            main.addItem(item)
            item.submenu = rendered
            switch menu.role {
            case .windows: windows = rendered
            case .help: help = rendered
            case nil: break
            }
        }
        return Menus(main: main, windows: windows, help: help, services: services)
    }
}
