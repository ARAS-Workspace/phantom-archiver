import AppKit

/// @witness MenuSpecTests
/// @witness MenuBarTests.testRenderingSendsTheAppsCommandsToTheirTargetAndTheWindowsUpTheChain
struct MenuSpec: Equatable {
    struct Shortcut: Equatable {
        let key: String
        let modifiers: NSEvent.ModifierFlags

        init(_ key: String, _ modifiers: NSEvent.ModifierFlags = .command) {
            self.key = key
            self.modifiers = modifiers
        }
    }

    enum Action: Equatable {
        case command(Command)
        case standard(Selector)
    }

    enum Submenu: Equatable {
        case openRecent
        case services
    }

    enum Item: Equatable {
        case action(Action, title: String, shortcut: Shortcut?)
        case submenu(Submenu, title: String)
        case separator
    }

    enum Role: Equatable {
        case windows, help
    }

    struct Menu: Equatable {
        let title: String
        let role: Role?
        let items: [Item]
    }

    let menus: [Menu]

    static func command(_ command: Command, _ title: String, _ shortcut: Shortcut? = nil) -> Item {
        .action(.command(command), title: title, shortcut: shortcut)
    }

    static func standard(_ action: Selector, _ title: String, _ shortcut: Shortcut? = nil) -> Item {
        .action(.standard(action), title: title, shortcut: shortcut)
    }

    static func menu(_ title: String, _ items: [Item], appTarget: CommandResponder?, recent: NSMenuDelegate?,
                     services: NSMenu? = nil) -> NSMenu {
        let menu = NSMenu(title: title)
        for item in items {
            switch item {
            case .action(let action, let title, let shortcut):
                let rendered: NSMenuItem
                switch action {
                case .command(let command):
                    rendered = NSMenuItem(command, title: title, keyEquivalent: shortcut?.key ?? "", appTarget: appTarget)
                case .standard(let selector):
                    rendered = NSMenuItem(title: title, action: selector, keyEquivalent: shortcut?.key ?? "")
                }
                if let shortcut { rendered.keyEquivalentModifierMask = shortcut.modifiers }
                menu.addItem(rendered)
            case .submenu(.openRecent, let title):
                let parent = menu.addItem(withTitle: title, action: nil, keyEquivalent: "")
                let recentMenu = NSMenu(title: title)
                recentMenu.delegate = recent
                parent.submenu = recentMenu
            case .submenu(.services, let title):
                let submenu = services ?? NSMenu(title: title)
                submenu.title = title
                menu.addItem(withTitle: title, action: nil, keyEquivalent: "").submenu = submenu
            case .separator:
                menu.addItem(.separator())
            }
        }
        return menu
    }
}
