import AppKit

/// @witness HostWindowToolbarTests.testTheItemsAreBuiltFromTheSpec
/// @witness HostWindowToolbarTests.testTheButtonsAndMenuItemsRunTheirCommands
struct ToolbarSpec {
    enum Item {
        case command(Command, symbol: String, label: String, tip: String)
        case menu(Command, symbol: String, label: String, tip: String, items: [(command: Command, title: String)])
        case search(label: String, placeholder: String)
        case navigation(label: String, steps: [Step])
        case choice(label: String, steps: [Step])
        case language
        case flexibleSpace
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
final class ToolbarBuilder: NSObject, NSToolbarDelegate, NSToolbarItemValidation {
    private let spec: ToolbarSpec
    private let localization: LocalizationManager
    private let search: (String) -> Void
    private let validate: (NSToolbarItem) -> Bool
    private let isOn: (Command) -> Bool
    private let perform: (Command) -> Void

    init(spec: ToolbarSpec, localization: LocalizationManager, search: @escaping (String) -> Void,
         validate: @escaping (NSToolbarItem) -> Bool, isOn: @escaping (Command) -> Bool = { _ in false },
         perform: @escaping (Command) -> Void = { _ in }) {
        self.spec = spec
        self.localization = localization
        self.search = search
        self.validate = validate
        self.isOn = isOn
        self.perform = perform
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
            let group = NSToolbarItemGroup(itemIdentifier: id)
            group.subitems = steps.indices.map { button(NSToolbarItem.Identifier("\(id.rawValue).\($0)"), steps[$0].command, steps[$0].symbol) }
            group.isNavigational = true
            item = group
        case let .choice(_, steps):
            let images = steps.map { NSImage(systemSymbolName: $0.symbol, accessibilityDescription: nil) ?? NSImage() }
            let group = NSToolbarItemGroup(itemIdentifier: id, images: images, selectionMode: .selectOne,
                                           labels: steps.map { _ in "" }, target: self, action: #selector(chose(_:)))
            group.controlRepresentation = .expanded
            item = group
        case .language:
            item = languageFlag(id)
        case .flexibleSpace:
            return nil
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

    private func languageFlag(_ id: NSToolbarItem.Identifier) -> NSToolbarItem {
        let flag = NSToolbarItem(itemIdentifier: id)
        flag.target = self
        flag.action = #selector(switchLanguage(_:))
        flag.isBordered = true
        let row = NSMenuItem(title: "", action: #selector(switchLanguage(_:)), keyEquivalent: "")
        row.target = self
        flag.menuFormRepresentation = row
        return flag
    }

    @objc private func searchChanged(_ sender: NSSearchField) {
        search(sender.stringValue)
    }

    private func steps(of item: NSToolbarItem) -> [ToolbarSpec.Step]? {
        guard let index = spec.items.indices.first(where: { identifier($0) == item.itemIdentifier }),
              case let .choice(_, steps) = spec.items[index] else { return nil }
        return steps
    }

    /// @witness HostWindowToolbarTests.testAChoiceShowsWhatIsOnAndRunsTheCommandChosen
    @objc private func chose(_ sender: NSToolbarItemGroup) {
        guard let steps = steps(of: sender), steps.indices.contains(sender.selectedIndex) else { return }
        perform(steps[sender.selectedIndex].command)
    }

    /// @witness HostWindowToolbarTests.testTheFlagSwitchesToTheOtherLanguage
    /// @witness LanguageSwitchTests.testTheFlagSwitchesTheLanguageEverywhere
    @objc private func switchLanguage(_ sender: Any?) {
        localization.current = localization.current.other
    }

    /// @witness HostWindowToolbarTests.testTheFlagSwitchesToTheOtherLanguage
    static func flag(_ language: LocalizationManager.Language) -> NSImage {
        let text = NSAttributedString(string: language.flag, attributes: [.font: NSFont.systemFont(ofSize: 17)])
        let image = NSImage(size: text.size(), flipped: false) { rect in
            text.draw(in: rect)
            return true
        }
        image.accessibilityDescription = language.displayName
        return image
    }

    /// @witness HostWindowToolbarTests.testAChoiceShowsWhatIsOnAndRunsTheCommandChosen
    func validateToolbarItem(_ item: NSToolbarItem) -> Bool {
        guard let steps = steps(of: item) else { return true }
        if let on = steps.firstIndex(where: { isOn($0.command) }) { (item as? NSToolbarItemGroup)?.selectedIndex = on }
        return true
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
        case let .navigation(label, steps), let .choice(label, steps):
            item.label = loc.t(label)
            for (button, step) in zip((item as? NSToolbarItemGroup)?.subitems ?? [], steps) {
                button.label = loc.t(step.label)
                button.toolTip = loc.t(step.label)
            }
        case .language:
            let other = loc.current.other
            item.toolTip = other.displayName
            item.image = Self.flag(other)
            item.menuFormRepresentation?.title = "\(other.flag) \(other.displayName)"
        case .flexibleSpace:
            break
        }
    }
}
