import AppKit

extension ArchiveWindow {
    /// @witness ArchiveWindowCommandTests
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
        case .openSelected: openSelected()
        case .quickLook: list.quickLook()
        case .expandAll: list.outline.expandItem(nil, expandChildren: true)
        case .collapseAll: list.outline.collapseItem(nil, collapseChildren: true)
        case .refresh: reload()
        case .revealArchive: if let path = model.archivePath { Ops.revealInFinder(path) }
        case .closeArchive: closeArchive()
        case .goBack: go { $0.goBack() }
        case .goForward: go { $0.goForward() }
        case .enclosingFolder: go { $0.goUp() }
        case .showAbout, .checkForUpdates, .showSettings, .showAssociations, .installQuickActions, .openHelp, .openReleaseNotes:
            break
        }
    }

    /// @witness ArchiveWindowViewTests.testClosingTheArchiveEmptiesTheWindow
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

    /// @witness ArchiveWindowBrowsingTests.testOpenGoesIntoAFolderAndBackComesOut
    func openSelected() {
        let nodes = list.selectedNodes()
        if nodes.count == 1, let folder = nodes.first, folder.isDir { return enter(folder) }
        for node in nodes { openItem(node) }
    }

    /// @witness ArchiveWindowBrowsingTests.testOpenGoesIntoAFolderAndBackComesOut
    func enter(_ folder: Node) {
        go { $0.enter(folder) }
    }

    /// @witness ArchiveWindowBrowsingTests.testOpenGoesIntoAFolderAndBackComesOut
    /// @witness ArchiveWindowBrowsingTests.testASearchEndsWhenAFolderIsEntered
    private func go(_ move: (ArchiveWindowModel) -> Void) {
        let left = model.folder.path
        if !model.filterText.isEmpty {
            model.filterText = ""
            model.applyFilter()
            host?.clearSearch()
        }
        move(model)
        list.reload()
        if let child = model.folder.children.first(where: { $0.path == left }) { list.select(child) }
    }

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

    func keep(_ password: String?) {
        model.password = password ?? model.password
    }

    private func selectedPaths() -> [String] { ArchiveWindowModel.paths(for: list.selectedNodes()) }

    // MARK: Drops

    /// @witness ArchiveWindowTests.testItemsDroppedOntoAnOpenArchiveOpenOrCreateArchives
    /// @witness ArchiveWindowTests.testArchivesDroppedAloneOpenInTheirOwnWindows
    /// @witness ArchiveWindowTests.testOpeningAVolumeSetOpensItOnce
    /// @witness ArchiveWindowTests.testAnArchiveDroppedOntoAnEmptyWindowOpensInIt
    func handleDrop(_ urls: [URL]) {
        Dialogs.later { [weak self] in self?.openOrCreateArchives(from: urls) }
    }

    private func openOrCreateArchives(from urls: [URL]) {
        let picked = VolumeSets.firstVolumes(urls.map { $0.path })
        for archive in picked where AppDelegate.isArchive(archive) {
            AppDelegate.shared.openArchive(archive, reuse: self)
        }
        let others = picked.filter { !AppDelegate.isArchive($0) }
        if !others.isEmpty {
            AppDelegate.shared.compressWithDialog(items: others, host: window) { [weak self] path in
                if let self, let path { AppDelegate.shared.openArchive(path, reuse: self) }
            }
        }
    }
}
