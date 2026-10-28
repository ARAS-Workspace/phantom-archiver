import AppKit

/// A window's toolbar as data, as MenuSpec is the menus': each button runs a Command, a button with a menu runs one of
/// its own and holds others, and the search field hands what it holds to the window's model. Labels, tips and the
/// placeholder are keys, read when the toolbar is built and again when the language changes. AppKit builds it: a button
/// with a menu is an NSMenuToolbarItem, which VoiceOver names and a test can press, unlike SwiftUI's.
struct ToolbarSpec {
    enum Item {
        case command(Command, symbol: String, label: String, tip: String)
        case menu(Command, symbol: String, label: String, tip: String, items: [(command: Command, title: String)])
        case search(label: String, placeholder: String)
        case flexibleSpace
        /// The app's icon, before the title: a navigational item, which a unified toolbar puts at its leading edge. It
        /// runs nothing, AppKit leaves a view item unvalidated, and VoiceOver passes over an image without a
        /// description, as the title beside it names the app.
        case appIcon
    }

    /// The toolbar's identifier
    let name: String
    /// Where the toolbar stands: beside the title (.unified) or under it (.expanded)
    let style: NSWindow.ToolbarStyle
    let items: [Item]
}

/// A sender that carries the command it runs, as a menu item does in its represented object.
protocol CommandCarrying {
    var command: Command? { get }
}

final class CommandToolbarItem: NSToolbarItem, CommandCarrying {
    var command: Command?
}

final class CommandMenuToolbarItem: NSMenuToolbarItem, CommandCarrying {
    var command: Command?
    /// Whether the window allows the item's command: AppKit leaves a button with a menu enabled whatever its window
    /// answers, so it asks itself when AppKit validates it.
    var validator: ((NSToolbarItem) -> Bool)?

    override func validate() {
        guard let validator else { return super.validate() }
        isEnabled = validator(self)
    }
}

/// Builds and relabels the toolbar a ToolbarSpec describes, for a window whose controller runs the commands.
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

    /// The toolbar, as it is: not customizable, so nothing about it is saved.
    func toolbar() -> NSToolbar {
        let toolbar = NSToolbar(identifier: spec.name)
        toolbar.delegate = self
        toolbar.displayMode = .iconAndLabel
        toolbar.allowsUserCustomization = false
        toolbar.autosavesConfiguration = false
        return toolbar
    }

    private func identifier(_ index: Int) -> NSToolbarItem.Identifier {
        if case .flexibleSpace = spec.items[index] { return .flexibleSpace }
        return NSToolbarItem.Identifier("\(spec.name).\(index)")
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
            let button = CommandToolbarItem(itemIdentifier: id)
            button.command = command
            button.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
            button.action = .performCommand
            button.isBordered = true
            item = button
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
        case .appIcon:
            item = Self.appIconItem(id)
        case .flexibleSpace:
            return nil
        }
        label(item, index)
        return item
    }

    /// The side of the app's icon before the title, as tall as a button with its label under it.
    static let appIconSide: CGFloat = 32

    private static func appIconItem(_ id: NSToolbarItem.Identifier) -> NSToolbarItem {
        let item = NSToolbarItem(itemIdentifier: id)
        let icon = NSImageView(image: NSApp.applicationIconImage ?? NSImage())
        icon.imageScaling = .scaleProportionallyUpOrDown
        icon.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([icon.widthAnchor.constraint(equalToConstant: appIconSide),
                                     icon.heightAnchor.constraint(equalToConstant: appIconSide)])
        item.view = icon
        item.isNavigational = true
        return item
    }

    @objc private func searchChanged(_ sender: NSSearchField) {
        search(sender.stringValue)
    }

    /// Writes every item's texts again in the manager's language.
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
            // Without it VoiceOver names the button by its symbol: "Arrow Down Circle"
            item.image?.accessibilityDescription = loc.t(label)
            for (menuItem, entry) in zip((item as? NSMenuToolbarItem)?.menu.items ?? [], entries) { menuItem.title = loc.t(entry.title) }
        case let .search(label, placeholder):
            item.label = loc.t(label)
            (item as? NSSearchToolbarItem)?.searchField.placeholderString = loc.t(placeholder)
        case .appIcon, .flexibleSpace:
            break
        }
    }
}
