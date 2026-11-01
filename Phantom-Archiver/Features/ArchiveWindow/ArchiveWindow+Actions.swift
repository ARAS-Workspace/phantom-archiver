import AppKit

extension ArchiveWindow {
    /// @witness ArchiveWindowCommandTests
    func perform(_ command: Command) {
        switch command {
        case .openArchive: AppDelegate.shared.openChosen(reuse: self)
        case .newArchive: AppDelegate.shared.compressChosen(host: window, reuse: self)
        case .extractHere: extractHere()
        case .extractToFolder: extractToFolder()
        case .extractTo: extractTo()
        case .extractSelectedHere: extractSelectedHere()
        case .extractSelectedTo: extractSelectedTo()
        case .testArchive: testArchive()
        case .showPreview: showsPreview.toggle()
        case .openSelected: openSelected()
        case .quickLook: list.quickLook()
        case .expandAll: list.outline.expandItem(nil, expandChildren: true)
        case .collapseAll: list.outline.collapseItem(nil, collapseChildren: true)
        case .refresh: reload()
        case .revealArchive: if let path = model.revealedPath { Ops.revealInFinder(path) }
        case .closeArchive: closeArchive()
        case .goBack: go { $0.goBack() }
        case .goForward: go { $0.goForward() }
        case .enclosingFolder: go { $0.goUp() }
        case .find: host?.beginSearch()
        case .showAbout, .checkForUpdates, .showSettings, .showAssociations, .installQuickActions, .openHelp, .openReleaseNotes:
            break
        }
    }

    /// @witness ArchiveWindowViewTests.testClosingTheArchiveEmptiesTheWindow
    private func closeArchive() {
        model.close()
        dropCopy()
        list.clearPreview()
        showsPreview = false
        host?.clearSearch()
        window?.representedURL = nil
    }

    /// @witness ArchiveWindowTests.testANestedWindowExtractsBesideTheOuterArchive
    private func extractHere() {
        guard let folder = model.extractionFolder else { return }
        extract(names: nil, dest: folder)
    }

    /// @witness ArchiveWindowTests.testANestedWindowExtractsBesideTheOuterArchive
    private func extractToFolder() {
        guard let folder = model.extractionFolder, let name = model.title else { return }
        extract(names: nil, dest: Ops.folderNamedAfterArchive((folder as NSString).appendingPathComponent(name)))
    }

    private func extractTo() {
        guard let folder = model.extractionFolder else { return }
        guard let dest = Dialogs.chooseFolder(title: loc.t("panel_extract_destination"), prompt: loc.t("extract"),
                                              initial: folder) else { return }
        extract(names: nil, dest: dest)
    }

    private func extractSelectedHere() {
        guard let folder = model.extractionFolder else { return }
        let names = selectedPaths()
        guard !names.isEmpty else { return }
        extract(names: names, dest: folder)
    }

    private func extractSelectedTo() {
        guard let folder = model.extractionFolder else { return }
        let names = selectedPaths()
        guard !names.isEmpty else { return }
        guard let dest = Dialogs.chooseFolder(title: loc.t("panel_extract_selected_destination"), prompt: loc.t("extract"),
                                              initial: folder) else { return }
        extract(names: names, dest: dest)
    }

    private func extract(names: [String]?, dest: String) {
        guard let info = model.info else { return }
        operations += 1
        Ops.extract(.init(info: info, names: names, dest: dest), password: model.password, accepted: model.passwordAccepted,
                    host: window) { [weak self] ok, pw in
            self?.operations -= 1
            self?.model.keep(pw, accepted: ok)
            if ok { Ops.revealExtracted(info: info, names: names, dest: dest) }
        }
    }

    private func testArchive() {
        guard let info = model.info else { return }
        operations += 1
        Ops.test(info: info, password: model.password, accepted: model.passwordAccepted, host: window) { [weak self] ok, pw in
            self?.operations -= 1
            self?.model.keep(pw, accepted: ok)
        }
    }

    /// @witness ArchiveWindowBrowsingTests.testOpenGoesIntoAFolderAndBackComesOut
    func openSelected() {
        let nodes = model.selection
        if nodes.count == 1, let folder = nodes.first, folder.isDir { return enter(folder) }
        for node in nodes { openItem(node) }
    }

    /// @witness ArchiveWindowBrowsingTests.testOpenGoesIntoAFolderAndBackComesOut
    func enter(_ folder: Node) {
        go { $0.enter(folder) }
    }

    /// @witness ArchiveWindowBrowsingTests.testOpenGoesIntoAFolderAndBackComesOut
    /// @witness ArchiveWindowBrowsingTests.testASearchEndsWhenAFolderIsEntered
    /// @witness ArchiveWindowBrowsingTests.testAFolderEnteredOpensAtItsTop
    private func go(_ move: (ArchiveWindowModel) -> Void) {
        let left = model.folder.path
        if !model.filterText.isEmpty {
            model.filterText = ""
            model.applyFilter()
            host?.clearSearch()
        }
        move(model)
        list.reload()
        if let child = model.folder.children.first(where: { $0.path.utf8.elementsEqual(left.utf8) }) {
            list.select(child)
        } else {
            list.showTop()
        }
    }

    /// @witness ArchiveWindowTests.testAFileInsideGoesToItsApp
    /// @witness ArchiveWindowTests.testAnArchiveInsideOpensInAWindowOfItsOwn
    /// @witness ArchiveWindowTests.testAVolumeSetInsideOpensWhole
    /// @witness ArchiveWindowTests.testAnArchiveInsideAskedForTwiceOpensOnce
    func openItem(_ node: Node) {
        let files = node.parent?.children.filter { !$0.isDir } ?? [node]
        let set = VolumeSets.members(of: node.name, in: files.map(\.name)).compactMap { name in files.first { $0.name == name } }
        let first = set.first ?? node
        guard Formats.isArchive(first.name) else {
            return extractCopy(of: [node]) { copy in
                if let copy { Dialogs.open(URL(fileURLWithPath: ArchiveWindowModel.extracted(node, in: copy))) }
            }
        }
        guard let origin = model.origin(of: first), !opening.contains(origin) else { return }
        if let shown = AppDelegate.shared.windows.first(where: { $0.model.origin == origin }) {
            shown.window?.makeKeyAndOrderFront(nil)
            return
        }
        opening.insert(origin)
        extractCopy(of: set.isEmpty ? [node] : set) { [weak self] copy in
            self?.opening.remove(origin)
            guard let copy else { return }
            AppDelegate.shared.openNested(ArchiveWindowModel.extracted(first, in: copy), from: origin, copy: copy)
        }
    }

    private func extractCopy(of nodes: [Node], then use: @escaping (String?) -> Void) {
        guard let info = model.info else { return use(nil) }
        let copy = TempDirs.make(.open)
        Ops.extract(Ops.Extraction(info: info, names: nodes.map(\.path), dest: copy), password: model.password,
                    accepted: model.passwordAccepted, host: window, quiet: true) { [weak self] ok, pw in
            self?.model.keep(pw, accepted: ok)
            use(ok ? copy : nil)
        }
    }

    private func selectedPaths() -> [String] { ArchiveWindowModel.paths(for: model.selection) }

    // MARK: Drops

    /// @witness ArchiveWindowTests.testItemsDroppedOntoAnOpenArchiveOpenOrCreateArchives
    /// @witness ArchiveWindowTests.testArchivesDroppedAloneOpenInTheirOwnWindows
    /// @witness ArchiveWindowTests.testOpeningAVolumeSetOpensItOnce
    /// @witness ArchiveWindowTests.testAnArchiveDroppedOntoAnEmptyWindowOpensInIt
    func handleDrop(_ urls: [URL]) {
        MainLoop.later { [weak self] in self?.openOrCreateArchives(from: urls) }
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
