import AppKit

/// What the window's menus, toolbar and list do to the archive it shows.
extension ArchiveWindow {
    func perform(_ command: Command) {
        switch command {
        case .openArchive: openArchive()
        case .newArchive: newArchive()
        case .extractHere: extractHere()
        case .extractToFolder: extractToFolder()
        case .extractTo: extractTo()
        case .extractSelectedHere: extractSelectedHere()
        case .extractSelectedTo: extractSelectedTo()
        case .testArchive: testArchive()
        case .showInfo: showsInspector.toggle()
        case .addFiles: addFiles()
        case .deleteSelected: deleteSelected()
        case .openSelected: openSelected()
        case .quickLook: list.quickLook()
        case .expandAll: list.outline.expandItem(nil, expandChildren: true)
        case .collapseAll: list.outline.collapseItem(nil, collapseChildren: true)
        case .refresh: reload()
        case .revealArchive: if let path = model.archivePath { Ops.revealInFinder(path) }
        case .closeArchive: closeArchive()
        case .showAbout, .checkForUpdates, .showSettings, .showAssociations, .installQuickActions, .openHelp, .openReleaseNotes:
            break
        }
    }

    /// Lets go of the archive and brings the window back as it came up, its search field empty and its panel closed.
    private func closeArchive() {
        model.close()
        showsInspector = false
        host?.clearSearch()
        window?.representedURL = nil
    }

    private func openArchive() {
        let files = Dialogs.chooseFiles(title: loc.t("panel_open_archive_title"), prompt: loc.t("open"), archivesOnly: true)
        for f in files { AppDelegate.shared.openArchive(f, reuse: model.info == nil ? self : nil) }
    }

    private func newArchive() {
        let items = Dialogs.chooseFiles(title: loc.t("panel_compress_message"), prompt: loc.t("choose"), archivesOnly: false)
        guard !items.isEmpty else { return }
        AppDelegate.shared.compressWithDialog(items: items, host: window) { [weak self] path in
            guard let self, let path else { return }
            AppDelegate.shared.openArchive(path, reuse: self.model.info == nil ? self : nil)
        }
    }

    private func extractHere() {
        guard let info = model.info else { return }
        let dest = (info.path as NSString).deletingLastPathComponent
        extract(names: nil, dest: dest)
    }

    private func extractToFolder() {
        guard let info = model.info else { return }
        extract(names: nil, dest: Ops.folderNamedAfterArchive(info.path))
    }

    private func extractTo() {
        guard let info = model.info else { return }
        guard let dest = Dialogs.chooseFolder(title: loc.t("panel_extract_destination"), prompt: loc.t("extract"),
                                              initial: (info.path as NSString).deletingLastPathComponent) else { return }
        extract(names: nil, dest: dest)
    }

    private func extractSelectedHere() {
        guard let info = model.info else { return }
        let names = selectedPaths()
        guard !names.isEmpty else { return }
        extract(names: names, dest: (info.path as NSString).deletingLastPathComponent)
    }

    private func extractSelectedTo() {
        guard let info = model.info else { return }
        let names = selectedPaths()
        guard !names.isEmpty else { return }
        guard let dest = Dialogs.chooseFolder(title: loc.t("panel_extract_selected_destination"), prompt: loc.t("extract"),
                                              initial: (info.path as NSString).deletingLastPathComponent) else { return }
        extract(names: names, dest: dest)
    }

    private func extract(names: [String]?, dest: String) {
        guard let info = model.info else { return }
        Ops.extract(.init(info: info, names: names, dest: dest), password: model.password, host: window) { [weak self] ok, pw in
            self?.keep(pw)
            if ok { Ops.revealExtracted(info: info, names: names, dest: dest) }
        }
    }

    private func testArchive() {
        guard let info = model.info else { return }
        Ops.test(info: info, password: model.password, host: window) { [weak self] _, pw in
            self?.keep(pw)
        }
    }

    private func addFiles() {
        guard model.info != nil else { newArchive(); return }
        let items = Dialogs.chooseFiles(title: loc.t("panel_add_files_message"), prompt: loc.t("add"), archivesOnly: false)
        guard !items.isEmpty else { return }
        addItems(items)
    }

    func addItems(_ items: [String]) {
        guard let info = model.info else { return }
        Ops.add(info: info, items: items, password: model.password, host: window) { [weak self] ok, pw in
            guard let self else { return }
            self.keep(pw)
            if ok { self.reload() }
        }
    }

    /// Moves the items at `names` into `folder`, "" for the top, as a drag inside the list asks, and selects them where
    /// they went.
    func moveItems(_ names: [String], into folder: String) {
        guard let info = model.info else { return }
        Ops.move(.init(info: info, names: names, folder: folder), password: model.password, host: window) { [weak self] ok, pw in
            guard let self else { return }
            self.keep(pw)
            guard ok else { return }
            self.reload()
            self.list.reveal(names.map { Ops.movePairs([$0], into: folder).first?.to ?? $0 })
        }
    }

    private func deleteSelected() {
        guard let info = model.info else { return }
        let names = selectedPaths()
        guard !names.isEmpty else { return }
        if let shared = ArchiveWindowModel.sharedName(among: self.list.selectedNodes(), in: model.root) {
            Dialogs.error(loc.t("delete_failed_title"), loc.t("delete_shared_name", shared))
            return
        }
        let list = names.prefix(5).map { ($0 as NSString).lastPathComponent }.joined(separator: ", ") + (names.count > 5 ? " …" : "")
        guard
            Dialogs.confirm(
                loc.t("delete_confirm_title", names.count), list + loc.t("delete_confirm_irreversible"), okTitle: loc.t("delete"),
                destructive: true)
        else { return }
        Ops.delete(info: info, names: names, password: model.password, host: window) { [weak self] ok, pw in
            guard let self else { return }
            self.keep(pw)
            if ok { self.reload() }
        }
    }

    func openSelected() {
        for node in list.selectedNodes() { openItem(node) }
    }

    /// Opens `node`, extracted into a temporary folder, in the app the system gives it.
    func openItem(_ node: Node) {
        guard let info = model.info else { return }
        let tmp = TempDirs.make("open")
        let extraction = Ops.Extraction(info: info, names: [node.path], dest: tmp)
        Ops.extract(extraction, password: model.password, host: window, quiet: true) { [weak self] ok, pw in
            self?.keep(pw)
            guard ok else { return }
            let target = ArchiveWindowModel.extracted(node, in: tmp)
            NSWorkspace.shared.open(URL(fileURLWithPath: target))
        }
    }

    /// Keeps the password an operation was given, for the next one.
    func keep(_ password: String?) {
        model.password = password ?? model.password
    }

    /// Archive paths of the selected nodes (folders that already cover their children are collapsed)
    private func selectedPaths() -> [String] { ArchiveWindowModel.paths(for: list.selectedNodes()) }

    // MARK: Drops

    /// Items dropped onto the window: onto an open archive, a drop with anything but archives in it goes in whole;
    /// archives alone open in windows of their own, a volume set once, from its first volume; other items dropped onto
    /// the empty window are compressed.
    func handleDrop(_ urls: [URL]) {
        let paths = urls.map { $0.path }
        // The archives among the items are added too, not left out without a word
        if model.info != nil, paths.contains(where: { !AppDelegate.isArchive($0) }) {
            DispatchQueue.main.async { [weak self] in self?.addItems(paths) }
            return
        }
        let picked = VolumeSets.firstVolumes(paths)
        for archive in picked where AppDelegate.isArchive(archive) {
            AppDelegate.shared.openArchive(archive, reuse: model.info == nil ? self : nil)
        }
        let others = picked.filter { !AppDelegate.isArchive($0) }
        if !others.isEmpty {
            AppDelegate.shared.compressWithDialog(items: others, host: window) { [weak self] path in
                if let self, let path { AppDelegate.shared.openArchive(path, reuse: self) }
            }
        }
    }
}
