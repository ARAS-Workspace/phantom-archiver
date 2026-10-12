import AppKit

/// The menu bar, its Open Recent submenu and the About panel; the menus are built again when the language changes.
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

    @objc func showAbout(_ sender: Any?) {
        let credits = NSMutableAttributedString()
        let para = NSMutableParagraphStyle(); para.alignment = .center
        let base: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 12), .foregroundColor: NSColor.labelColor, .paragraphStyle: para,
        ]
        credits.append(NSAttributedString(string: loc.t("about_developer"), attributes: base))
        var link = base
        link[.link] = URL(string: "https://github.com/mstcvk/MacRAR")!
        link[.foregroundColor] = NSColor.linkColor
        credits.append(NSAttributedString(string: "github.com/mstcvk/MacRAR", attributes: link))
        credits.append(
            NSAttributedString(
                string: loc.t("about_third_party"),
                attributes: [.font: NSFont.systemFont(ofSize: 10), .foregroundColor: NSColor.secondaryLabelColor, .paragraphStyle: para]))
        NSApp.activate(ignoringOtherApps: true)
        NSApp.orderFrontStandardAboutPanel(options: [
            .credits: credits,
            .applicationVersion: AppInfo.version,
            .applicationName: AppInfo.name,
            NSApplication.AboutPanelOptionKey(rawValue: "Copyright"): "© 2026 Mesut Çevik",
        ])
    }

    // MARK: Menu

    /// A language change: the menus are rebuilt and the Finder Quick Actions take their new names.
    @objc func languageDidChange() {
        buildMenu()
        if QuickActions.ownedByThisCopy { QuickActions.relocalize() }
    }

    /// The menu bar in the current language: the app, File, Edit, View, Window and Help menus.
    func buildMenu() {
        let main = NSMenu()
        let window = windowMenu(), help = helpMenu()
        for menu in [appMenu(), fileMenu(), editMenu(), viewMenu(), window, help] {
            let item = NSMenuItem()
            main.addItem(item)
            item.submenu = menu
        }
        NSApp.windowsMenu = window
        NSApp.helpMenu = help
        NSApp.mainMenu = main
    }

    /// About, updates, Settings, associations and Quick Actions, then hiding and quitting.
    private func appMenu() -> NSMenu {
        let app = NSMenu()
        app.addItem(NSMenuItem(.showAbout, title: loc.t("menu_about", AppInfo.name), appTarget: self))
        app.addItem(NSMenuItem(.checkForUpdates, title: loc.t("menu_check_for_updates"), appTarget: self))
        app.addItem(.separator())
        app.addItem(NSMenuItem(.showSettings, title: loc.t("menu_settings"), keyEquivalent: ",", appTarget: self))
        app.addItem(.separator())
        app.addItem(NSMenuItem(.showAssociations, title: loc.t("action_file_associations"), appTarget: self))
        app.addItem(NSMenuItem(.installQuickActions, title: loc.t("menu_install_quick_actions"), appTarget: self))
        app.addItem(.separator())
        app.addItem(withTitle: loc.t("menu_hide_app", AppInfo.name), action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        let hideOthers = app.addItem(
            withTitle: loc.t("menu_hide_others"), action: #selector(NSApplication.hideOtherApplications(_:)), keyEquivalent: "h")
        hideOthers.keyEquivalentModifierMask = [.command, .option]
        app.addItem(withTitle: loc.t("menu_show_all"), action: #selector(NSApplication.unhideAllApplications(_:)), keyEquivalent: "")
        app.addItem(.separator())
        app.addItem(withTitle: loc.t("menu_quit_app", AppInfo.name), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        return app
    }

    /// Opening, creating, extracting, testing and changing archives.
    private func fileMenu() -> NSMenu {
        let file = NSMenu(title: loc.t("menu_file"))
        file.addItem(NSMenuItem(.openArchive, title: loc.t("action_open_archive"), keyEquivalent: "o", appTarget: self))
        file.addItem(NSMenuItem(.newArchive, title: loc.t("action_new_archive"), keyEquivalent: "n", appTarget: self))
        let recentItem = file.addItem(withTitle: loc.t("menu_open_recent"), action: nil, keyEquivalent: "")
        let recent = NSMenu(title: loc.t("menu_open_recent"))
        recent.delegate = self
        recentItem.submenu = recent
        file.addItem(.separator())
        file.addItem(NSMenuItem(.extractHere, title: loc.t("action_extract_here"), keyEquivalent: "e", appTarget: self))
        let ef = NSMenuItem(.extractToFolder, title: loc.t("action_extract_to_folder"), keyEquivalent: "e", appTarget: self)
        ef.keyEquivalentModifierMask = [.command, .option]
        file.addItem(ef)
        let et = NSMenuItem(.extractTo, title: loc.t("action_extract_to"), keyEquivalent: "e", appTarget: self)
        et.keyEquivalentModifierMask = [.command, .shift]
        file.addItem(et)
        file.addItem(NSMenuItem(.extractSelectedHere, title: loc.t("action_extract_selected_here"), appTarget: self))
        file.addItem(NSMenuItem(.extractSelectedTo, title: loc.t("action_extract_selected_to"), appTarget: self))
        file.addItem(.separator())
        file.addItem(NSMenuItem(.testArchive, title: loc.t("action_test_archive"), keyEquivalent: "t", appTarget: self))
        file.addItem(NSMenuItem(.showInfo, title: loc.t("action_archive_info"), keyEquivalent: "i", appTarget: self))
        file.addItem(.separator())
        let add = NSMenuItem(.addFiles, title: loc.t("action_add_files"), keyEquivalent: "a", appTarget: self)
        add.keyEquivalentModifierMask = [.command, .shift]
        file.addItem(add)
        file.addItem(NSMenuItem(.deleteSelected, title: loc.t("action_delete_selected"), keyEquivalent: "\u{8}", appTarget: self))
        file.addItem(.separator())
        file.addItem(withTitle: loc.t("menu_close"), action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        return file
    }

    /// The standard editing commands, for the search field and the dialogs' text fields.
    private func editMenu() -> NSMenu {
        let edit = NSMenu(title: loc.t("menu_edit"))
        edit.addItem(withTitle: loc.t("menu_undo"), action: Selector(("undo:")), keyEquivalent: "z")
        let redo = edit.addItem(withTitle: loc.t("menu_redo"), action: Selector(("redo:")), keyEquivalent: "z")
        redo.keyEquivalentModifierMask = [.command, .shift]
        edit.addItem(.separator())
        edit.addItem(withTitle: loc.t("menu_cut"), action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: loc.t("menu_copy"), action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: loc.t("menu_paste"), action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: loc.t("menu_select_all"), action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        return edit
    }

    /// Quick Look, expanding and collapsing the tree, refreshing, and showing the archive in Finder.
    private func viewMenu() -> NSMenu {
        let view = NSMenu(title: loc.t("menu_view"))
        let ql = NSMenuItem(.quickLook, title: loc.t("action_quick_look"), keyEquivalent: " ", appTarget: self)
        ql.keyEquivalentModifierMask = []
        view.addItem(ql)
        view.addItem(.separator())
        let ea = NSMenuItem(.expandAll, title: loc.t("action_expand_all"),
                            keyEquivalent: String(UnicodeScalar(NSRightArrowFunctionKey)!), appTarget: self)
        ea.keyEquivalentModifierMask = [.command, .option]
        view.addItem(ea)
        let ca = NSMenuItem(.collapseAll, title: loc.t("action_collapse_all"),
                            keyEquivalent: String(UnicodeScalar(NSLeftArrowFunctionKey)!), appTarget: self)
        ca.keyEquivalentModifierMask = [.command, .option]
        view.addItem(ca)
        view.addItem(.separator())
        view.addItem(NSMenuItem(.refresh, title: loc.t("action_refresh"), keyEquivalent: "r", appTarget: self))
        let rv = NSMenuItem(.revealArchive, title: loc.t("action_show_in_finder"), keyEquivalent: "r", appTarget: self)
        rv.keyEquivalentModifierMask = [.command, .shift]
        view.addItem(rv)
        return view
    }

    /// The Window menu, which AppKit fills with the open windows.
    private func windowMenu() -> NSMenu {
        let win = NSMenu(title: loc.t("menu_window"))
        win.addItem(withTitle: loc.t("menu_minimize"), action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        win.addItem(withTitle: loc.t("menu_zoom"), action: #selector(NSWindow.performZoom(_:)), keyEquivalent: "")
        win.addItem(.separator())
        win.addItem(withTitle: loc.t("menu_bring_all_to_front"), action: #selector(NSApplication.arrangeInFront(_:)), keyEquivalent: "")
        return win
    }

    /// The README in the app's language and the changelog (Help.swift).
    private func helpMenu() -> NSMenu {
        let help = NSMenu(title: loc.t("menu_help"))
        help.addItem(NSMenuItem(.openHelp, title: loc.t("menu_help_app", AppInfo.name), keyEquivalent: "?", appTarget: self))
        help.addItem(NSMenuItem(.openReleaseNotes, title: loc.t("menu_release_notes"), appTarget: self))
        return help
    }
}

/// The app delegate answers the app's commands, sent to it from the menu bar; a window's command reaches it only
/// when no archive window is in front, and it refuses it, so the item stays disabled.
extension AppDelegate: CommandResponder, NSMenuItemValidation {
    @objc func performCommand(_ sender: Any?) { performCommand(from: sender) }

    func validateMenuItem(_ item: NSMenuItem) -> Bool { canPerformCommand(of: item) }

    func canPerform(_ command: Command) -> Bool { command.scope == .app }

    func perform(_ command: Command) {
        switch command {
        case .showAbout: showAbout(nil)
        case .checkForUpdates: checkForUpdates(nil)
        case .showSettings: showSettings(nil)
        case .showAssociations: showAssociations(nil)
        case .installQuickActions: installQuickActions()
        case .openHelp: openHelp(nil)
        case .openReleaseNotes: openReleaseNotes(nil)
        case .openArchive, .newArchive, .extractHere, .extractToFolder, .extractTo, .extractSelectedHere, .extractSelectedTo,
             .testArchive, .showInfo, .addFiles, .deleteSelected, .openSelected, .quickLook, .expandAll, .collapseAll, .refresh,
             .revealArchive:
            break
        }
    }
}
