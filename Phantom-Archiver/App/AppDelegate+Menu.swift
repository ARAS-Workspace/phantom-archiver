import AppKit

extension AppDelegate {
    // MARK: Open Recent menu
    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        let urls = NSDocumentController.shared.recentDocumentURLs.filter { FileManager.default.fileExists(atPath: $0.path) }
        for url in urls.prefix(15) {
            let item = menu.addItem(withTitle: url.lastPathComponent, action: #selector(openRecent(_:)), keyEquivalent: "")
            item.representedObject = url.path
            item.image = NSWorkspace.shared.icon(forFile: url.path); item.image?.size = NSSize(width: 16, height: 16)
            item.toolTip = url.path
            item.target = self
        }
        if urls.isEmpty {
            let none = menu.addItem(withTitle: "—", action: nil, keyEquivalent: ""); none.isEnabled = false
        } else {
            menu.addItem(.separator())
            let clear = menu.addItem(withTitle: loc.t("menu_clear_recent"), action: #selector(clearRecent(_:)), keyEquivalent: "")
            clear.target = self
        }
    }
    @objc func openRecent(_ sender: NSMenuItem) { if let path = sender.representedObject as? String { openArchive(path, reuse: nil) } }
    @objc func clearRecent(_ sender: Any?) { NSDocumentController.shared.clearRecentDocuments(nil) }

    // MARK: About

    @objc func showAbout(_ sender: Any?) { MainActor.assumeIsolated { AboutWindows.showAbout() } }

    // MARK: Language

    /// @witness LanguageSwitchTests.testQuickActionsThatCallThisAppTakeTheNewNames
    /// @witness LanguageSwitchTests.testALanguageChosenInSettingsAppliesEverywhere
    @objc func languageDidChange() {
        if QuickActions.ownedByThisCopy { QuickActions.relocalize() }
    }
}

/// @witness CommandRoutingTests.testTheAppDelegateAnswersOnlyTheAppsCommands
/// @witness CommandRoutingTests.testTheAppsCommandsReachTheirMethods
extension AppDelegate: CommandResponder, NSMenuItemValidation {
    @objc func performCommand(_ sender: Any?) { performCommand(from: sender) }

    func validateMenuItem(_ item: NSMenuItem) -> Bool { validate(item, loc) }

    func canPerform(_ command: Command) -> Bool { command.scope == .app || command == .openArchive || command == .newArchive }

    func perform(_ command: Command) {
        switch command {
        case .showAbout: showAbout(nil)
        case .checkForUpdates: checkForUpdates(nil)
        case .showSettings: showSettings(nil)
        case .showAssociations: showAssociations(nil)
        case .installQuickActions: installQuickActions()
        case .openHelp: openHelp(nil)
        case .openReleaseNotes: openReleaseNotes(nil)
        case .openArchive: openChosen(reuse: nil)
        case .newArchive: compressChosen(host: nil, reuse: nil)
        case .extractHere, .extractToFolder, .extractTo, .extractSelectedHere, .extractSelectedTo,
             .testArchive, .showPreview, .openSelected, .quickLook, .expandAll, .collapseAll, .refresh, .revealArchive,
             .closeArchive, .goBack, .goForward, .enclosingFolder, .find:
            break
        }
    }
}
