import AppKit

/// @witness HostWindowToolbarTests.testTheItemsAreBuiltFromTheSpec
/// @witness HostWindowToolbarTests.testTheButtonsAndMenuItemsRunTheirCommands
struct ToolbarSpec {
    enum Item {
        case command(Command, symbol: String, label: String, tip: String)
        case menu(Command, symbol: String, label: String, tip: String, items: [(command: Command, title: String)])
        case search(label: String, placeholder: String)
        case navigation(label: String, steps: [Step])
    }

    struct Step {
        let command: Command
        let symbol: String
        let label: String
    }

    let name: String
    let style: NSWindow.ToolbarStyle
    let items: [Item]
}

protocol CommandCarrying {
    var command: Command? { get }
}

final class CommandToolbarItem: NSToolbarItem, CommandCarrying {
    var command: Command?
}

final class CommandMenuToolbarItem: NSMenuToolbarItem, CommandCarrying {
    var command: Command?
    /// @witness HostWindowToolbarTests.testTheButtonWithAMenuIsEnabledAsTheModelAllows
    var validator: ((NSToolbarItem) -> Bool)?

    override func validate() {
        guard let validator else { return super.validate() }
        isEnabled = validator(self)
    }
}

/// @witness HostWindowToolbarTests
/// @witness HostWindowToolbarTests.testTheButtonWithAMenuIsNamedForVoiceOver
/// @witness HostWindowToolbarTests.testTheSearchFieldReachesTheModel
@MainActor
final class ToolbarBuilder: NSObject, NSToolbarDelegate {
    private let spec: ToolbarSpec
    private let localization: LocalizationManager
    private let search: (String) -> Void
    private let validate: (NSToolbarItem) -> Bool

    init(spec: ToolbarSpec, localization: LocalizationManager, search: @escaping (String) -> Void,
         validate: @escaping (NSToolbarItem) -> Bool) {
        self.spec = spec
        self.localization = localization
        self.search = search
        self.validate = validate
    }

    func toolbar() -> NSToolbar {
        let toolbar = NSToolbar(identifier: spec.name)
        toolbar.delegate = self
        toolbar.displayMode = .iconAndLabel
        toolbar.allowsUserCustomization = false
        toolbar.autosavesConfiguration = false
        return toolbar
    }

    private func identifier(_ index: Int) -> NSToolbarItem.Identifier {
        NSToolbarItem.Identifier("\(spec.name).\(index)")
    }

    func toolbarDefaultItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        spec.items.indices.map(identifier)
    }

    func toolbarAllowedItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        toolbarDefaultItemIdentifiers(toolbar)
    }

    func toolbar(_ toolbar: NSToolbar, itemForItemIdentifier id: NSToolbarItem.Identifier,
                 willBeInsertedIntoToolbar flag: Bool) -> NSToolbarItem? {
        guard let index = spec.items.indices.first(where: { identifier($0) == id }) else { return nil }
        let item: NSToolbarItem
        switch spec.items[index] {
        case let .command(command, symbol, _, _):
            item = button(id, command, symbol)
        case let .menu(command, symbol, _, _, entries):
            let button = CommandMenuToolbarItem(itemIdentifier: id)
            button.command = command
            button.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
            button.action = .performCommand
            button.validator = validate
            button.menu = NSMenu()
            for entry in entries {
                let menuItem = NSMenuItem(title: "", action: .performCommand, keyEquivalent: "")
                menuItem.representedObject = entry.command
                button.menu.addItem(menuItem)
            }
            item = button
        case .search:
            let field = NSSearchToolbarItem(itemIdentifier: id)
            field.searchField.target = self
            field.searchField.action = #selector(searchChanged(_:))
            field.searchField.sendsSearchStringImmediately = true
            item = field
        case let .navigation(_, steps):
            let group = NSToolbarItemGroup(itemIdentifier: id, images: steps.map { _ in NSImage() }, selectionMode: .momentary,
                                           labels: steps.map { _ in "" }, target: nil, action: nil)
            group.subitems = steps.indices.map { button(NSToolbarItem.Identifier("\(id.rawValue).\($0)"), steps[$0].command, steps[$0].symbol) }
            group.isNavigational = true
            item = group
        }
        label(item, index)
        return item
    }

    private func button(_ id: NSToolbarItem.Identifier, _ command: Command, _ symbol: String) -> CommandToolbarItem {
        let button = CommandToolbarItem(itemIdentifier: id)
        button.command = command
        button.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
        button.action = .performCommand
        button.isBordered = true
        return button
    }

    @objc private func searchChanged(_ sender: NSSearchField) {
        search(sender.stringValue)
    }

    /// @witness HostWindowToolbarTests.testTheTextsFollowTheLanguage
    func relabel(_ toolbar: NSToolbar) {
        for item in toolbar.items {
            guard let index = spec.items.indices.first(where: { identifier($0) == item.itemIdentifier }) else { continue }
            label(item, index)
        }
    }

    private func label(_ item: NSToolbarItem, _ index: Int) {
        let loc = localization
        switch spec.items[index] {
        case let .command(_, _, label, tip):
            item.label = loc.t(label)
            item.toolTip = loc.t(tip)
        case let .menu(_, _, label, tip, entries):
            item.label = loc.t(label)
            item.toolTip = loc.t(tip)
            item.image?.accessibilityDescription = loc.t(label)
            for (menuItem, entry) in zip((item as? NSMenuToolbarItem)?.menu.items ?? [], entries) { menuItem.title = loc.t(entry.title) }
        case let .search(label, placeholder):
            item.label = loc.t(label)
            (item as? NSSearchToolbarItem)?.searchField.placeholderString = loc.t(placeholder)
        case let .navigation(label, steps):
            item.label = loc.t(label)
            for (button, step) in zip((item as? NSToolbarItemGroup)?.subitems ?? [], steps) {
                button.label = loc.t(step.label)
                button.toolTip = loc.t(step.label)
                button.image?.accessibilityDescription = loc.t(step.label)
            }
        }
    }
}
