import AppKit

/// @witness CommandRoutingTests
/// @witness MenuSpecTests.testEveryCommandIsOffered
enum Command: String, CaseIterable {
    case showAbout, checkForUpdates, showSettings, showAssociations, installQuickActions, openHelp, openReleaseNotes
    case openArchive, newArchive
    case extractHere, extractToFolder, extractTo, extractSelectedHere, extractSelectedTo
    case testArchive, showInfo
    case openSelected, quickLook, expandAll, collapseAll, refresh, revealArchive, closeArchive
    case goBack, goForward, enclosingFolder
    case viewAsList, viewAsColumns

    enum Scope {
        case app
        case window
    }

    var scope: Scope {
        switch self {
        case .showAbout, .checkForUpdates, .showSettings, .showAssociations, .installQuickActions, .openHelp, .openReleaseNotes:
            return .app
        case .openArchive, .newArchive, .extractHere, .extractToFolder, .extractTo, .extractSelectedHere, .extractSelectedTo,
             .testArchive, .showInfo, .openSelected, .quickLook, .expandAll, .collapseAll, .refresh, .revealArchive,
             .closeArchive, .goBack, .goForward, .enclosingFolder, .viewAsList, .viewAsColumns:
            return .window
        }
    }

    init?(sender: Any?) {
        guard let command = (sender as? NSMenuItem)?.representedObject as? Command ?? (sender as? CommandCarrying)?.command
        else { return nil }
        self = command
    }
}

@objc protocol CommandAction {
    func performCommand(_ sender: Any?)
}

/// @witness CommandRoutingTests.testARefusedCommandIsNotPerformed
/// @witness HostWindowCommandTests.testValidationAsksTheModel
protocol CommandResponder: CommandAction {
    func canPerform(_ command: Command) -> Bool
    func perform(_ command: Command)
    func command(for sender: Any?) -> Command?
}

extension CommandResponder {
    func command(for sender: Any?) -> Command? { Command(sender: sender) }

    func performCommand(from sender: Any?) {
        guard let command = command(for: sender), canPerform(command) else { return }
        perform(command)
    }

    func canPerformCommand(of sender: NSValidatedUserInterfaceItem) -> Bool {
        guard let command = command(for: sender) else { return sender.action != nil }
        return canPerform(command)
    }
}

extension Selector {
    /// @witness CommandRoutingTests.testEveryCommandItemSendsItsCommandToItsResponder
    /// @witness CommandRoutingTests.testTheAppsCommandsReachTheirMethods
    static let performCommand = #selector(CommandAction.performCommand(_:))
}

extension NSMenuItem {
    convenience init(_ command: Command, title: String, keyEquivalent: String = "", appTarget: AnyObject?) {
        self.init(title: title, action: .performCommand, keyEquivalent: keyEquivalent)
        representedObject = command
        target = command.scope == .app ? appTarget : nil
    }
}
