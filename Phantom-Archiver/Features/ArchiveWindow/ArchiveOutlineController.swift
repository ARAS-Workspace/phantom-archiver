import AppKit
import Quartz

/// @witness ArchiveWindowBrowsingTests
/// @witness ArchiveWindowViewTests.testTheListFollowsTheWindowsLanguage
final class ArchiveOutlineController: NSViewController {
    let outline = ArchiveOutlineView()
    private let scroll = NSScrollView()
    private(set) weak var archive: ArchiveWindow?
    let model: ArchiveWindowModel
    private var language: LocalizationManager.Language?
    var previewURLs: [URL] = []
    var previewFolder: String?
    var previewGeneration = 0
    let promiseQueue: OperationQueue = {
        let queue = OperationQueue(); queue.maxConcurrentOperationCount = 1; return queue
    }()
    var dragNodes: [Node] = []
    var dragDecision: Bool?
    var dragOverwrite: Dialogs.OverwriteMode?
    var dragReplaceable: Set<String> = []
    var dragTempDir: String?
    var dragExtracted = false
    var dragExtractOK = false
    var dragPending = 0

    /// @witness UnseenWindowsTests.testAUserSeesTheWindows
    static var columnsAutosaveName: String? { UnseenWindows.isOn ? nil : "ArchiveOutline" }

    static let nameCol = NSUserInterfaceItemIdentifier("name")
    static let sizeCol = NSUserInterfaceItemIdentifier("size")
    static let packedCol = NSUserInterfaceItemIdentifier("packed")
    static let ratioCol = NSUserInterfaceItemIdentifier("ratio")
    static let dateCol = NSUserInterfaceItemIdentifier("date")
    static let crcCol = NSUserInterfaceItemIdentifier("crc")
    static let lockCol = NSUserInterfaceItemIdentifier("lock")

    init(archive: ArchiveWindow) {
        self.archive = archive
        model = archive.model
        super.init(nibName: nil, bundle: nil)
        setUpOutline()
    }

    required init?(coder: NSCoder) { fatalError("ArchiveOutlineController is made in code") }

    override func loadView() {
        view = scroll
    }

    private func setUpOutline() {
        func col(
            _ id: NSUserInterfaceItemIdentifier, _ title: String, width: CGFloat, min: CGFloat = 40, align: NSTextAlignment = .left
        ) -> NSTableColumn {
            let column = NSTableColumn(identifier: id)
            column.title = title
            column.width = width
            column.minWidth = min
            column.headerCell.alignment = align
            return column
        }
        outline.addTableColumn(col(Self.nameCol, "", width: 320, min: 160))
        outline.addTableColumn(col(Self.lockCol, "🔒", width: 28, min: 28, align: .center))
        outline.addTableColumn(col(Self.sizeCol, "", width: 90, align: .right))
        outline.addTableColumn(col(Self.packedCol, "", width: 90, align: .right))
        outline.addTableColumn(col(Self.ratioCol, "", width: 55, align: .right))
        outline.addTableColumn(col(Self.dateCol, "", width: 140))
        outline.addTableColumn(col(Self.crcCol, "CRC32", width: 80))
        for column in outline.tableColumns where column.identifier != Self.lockCol && column.identifier != Self.crcCol {
            column.sortDescriptorPrototype = NSSortDescriptor(key: column.identifier.rawValue, ascending: true)
        }
        outline.sortDescriptors = [NSSortDescriptor(key: "name", ascending: true)]
        if let name = Self.columnsAutosaveName {
            outline.autosaveName = name
            outline.autosaveTableColumns = true
        }
        keepNameFirst()
        followSortOrder()
        outline.onReturn = { [weak self] in self?.archive?.openSelected() }
        outline.onSpace = { [weak self] in self?.quickLook() }
        outline.outlineTableColumn = outline.tableColumns[0]
        outline.dataSource = self
        outline.delegate = self
        outline.allowsMultipleSelection = true
        outline.usesAlternatingRowBackgroundColors = true
        outline.rowSizeStyle = .default
        outline.autoresizesOutlineColumn = true
        outline.columnAutoresizingStyle = .firstColumnOnlyAutoresizingStyle
        outline.target = self
        outline.doubleAction = #selector(doubleClicked)
        outline.registerForDraggedTypes([.fileURL])
        outline.setDraggingSourceOperationMask(.copy, forLocal: false)

        scroll.documentView = outline
        scroll.hasVerticalScroller = true
        scroll.hasHorizontalScroller = true
        scroll.autohidesScrollers = true
    }

    /// @witness ArchiveWindowViewTests.testTheListFollowsTheWindowsLanguage
    func applyLanguage(_ localization: LocalizationManager) {
        guard language != localization.current else { return }
        language = localization.current
        let columnTitles: [NSUserInterfaceItemIdentifier: String] = [
            Self.nameCol: localization.t("column_name"), Self.sizeCol: localization.t("column_size"),
            Self.packedCol: localization.t("column_packed"), Self.ratioCol: localization.t("column_ratio"),
            Self.dateCol: localization.t("column_modified"),
        ]
        for (id, title) in columnTitles { outline.tableColumn(withIdentifier: id)?.title = title }
        outline.headerView?.needsDisplay = true
        outline.headerView?.menu = columnsMenu(localization)
        outline.menu = MenuSpec.menu("", MenuSpec.archiveContextMenu(loc: localization), appTarget: nil, recent: nil)
    }

    private func columnsMenu(_ localization: LocalizationManager) -> NSMenu {
        let menu = NSMenu()
        for id in [Self.lockCol, Self.sizeCol, Self.packedCol, Self.ratioCol, Self.dateCol, Self.crcCol] {
            let title = id == Self.lockCol ? localization.t("column_encrypted") : outline.tableColumn(withIdentifier: id)?.title ?? ""
            let item = NSMenuItem(title: title, action: #selector(toggleColumn(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = id
            menu.addItem(item)
        }
        return menu
    }

    /// @witness ArchiveWindowBrowsingTests.testTheHeaderMenuShowsAndHidesTheColumns
    @objc private func toggleColumn(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? NSUserInterfaceItemIdentifier else { return }
        outline.tableColumn(withIdentifier: id)?.isHidden.toggle()
    }

    // MARK: Showing the archive

    /// @witness ArchiveWindowBrowsingTests.testANewSortReachesEveryFolderAndTheFilter
    func reload() {
        reloadData()
        if model.folder.children.count == 1, let only = model.folder.children.first, only.isDir {
            outline.expandItem(only)
        }
    }

    /// @witness ArchiveWindowBrowsingTests.testANewOrderKeepsTheSelection
    /// @witness ArchiveWindowBrowsingTests.testRefreshKeepsTheSelectionAndTheOpenFolders
    func reloadData(selecting paths: [String]? = nil) {
        let paths = Set(paths ?? model.selection.map(\.path))
        outline.reloadData()
        reopen(model.folder)
        let rows = (0..<outline.numberOfRows).filter { (outline.item(atRow: $0) as? Node).map { paths.contains($0.path) } ?? false }
        outline.selectRowIndexes(IndexSet(rows), byExtendingSelection: false)
        syncSelection()
    }

    /// @witness ArchiveWindowBrowsingTests.testTheListHandsTheModelTheOrderItWasGiven
    func followSortOrder() {
        guard let descriptor = outline.sortDescriptors.first, let key = descriptor.key else { return }
        model.sort(by: key, ascending: descriptor.ascending)
    }

    /// @witness ArchiveWindowBrowsingTests.testTheNameColumnStaysFirst
    func keepNameFirst() {
        outline.moveColumn(outline.column(withIdentifier: Self.nameCol), toColumn: 0)
    }

    private func reopen(_ folder: Node) {
        for child in folder.children where child.isDir && model.expanded.contains(child.path) {
            outline.expandItem(child)
            reopen(child)
        }
    }

    /// @witness ArchiveWindowBrowsingTests.testOpenGoesIntoAFolderAndBackComesOut
    func select(_ node: Node) {
        let row = outline.row(forItem: node)
        guard row >= 0 else { return }
        outline.selectRowIndexes([row], byExtendingSelection: false)
        outline.scrollRowToVisible(row)
    }

    func showTop() {
        guard outline.numberOfRows > 0 else { return }
        outline.scrollRowToVisible(0)
    }

    func selectedNodes() -> [Node] {
        outline.selectedRowIndexes.compactMap { outline.item(atRow: $0) as? Node }
    }

    /// @witness ArchiveWindowBrowsingTests.testASelectionCountsEachItemsSizeOnce
    func syncSelection() {
        model.selection = selectedNodes()
    }

    @objc private func doubleClicked() {
        open(row: outline.clickedRow)
    }

    /// @witness ArchiveWindowBrowsingTests.testADoubleClickGoesIntoAFolder
    func open(row: Int) {
        guard row >= 0, let node = outline.item(atRow: row) as? Node else { return }
        if node.isDir { archive?.enter(node) } else { archive?.openItem(node) }
    }

    // MARK: Quick Look

    override func acceptsPreviewPanelControl(_ panel: QLPreviewPanel!) -> Bool { true }
    override func beginPreviewPanelControl(_ panel: QLPreviewPanel!) { panel.dataSource = self; panel.delegate = self }
    override func endPreviewPanelControl(_ panel: QLPreviewPanel!) {
        panel.dataSource = nil
        panel.delegate = nil
        clearPreview()
    }
}

extension ArchiveOutlineController: NSOutlineViewDataSource, NSOutlineViewDelegate {
    func outlineView(_ outlineView: NSOutlineView, numberOfChildrenOfItem item: Any?) -> Int {
        if let f = model.filtered { return item == nil ? f.count : 0 }
        return ((item as? Node) ?? model.folder).children.count
    }
    func outlineView(_ outlineView: NSOutlineView, child index: Int, ofItem item: Any?) -> Any {
        if let f = model.filtered { return f[index] }
        return ((item as? Node) ?? model.folder).children[index]
    }
    func outlineView(_ outlineView: NSOutlineView, isItemExpandable item: Any) -> Bool {
        if model.filtered != nil { return false }
        return (item as? Node)?.isDir ?? false
    }

    func outlineView(_ outlineView: NSOutlineView, viewFor tableColumn: NSTableColumn?, item: Any) -> NSView? {
        guard let col = tableColumn, let node = item as? Node else { return nil }
        let id = col.identifier
        let cell = outlineView.makeView(withIdentifier: id, owner: self) as? NSTableCellView ?? Self.makeCell(for: id)
        let entry = node.entry
        switch id {
        case Self.nameCol:
            cell.textField?.stringValue = model.filtered != nil ? node.path : node.name
            (cell as? NameCell)?.show(TypeIcon.icon(for: node))
        case Self.sizeCol:
            cell.textField?.stringValue = Fmt.size(node.totalSize)
        case Self.packedCol:
            cell.textField?.stringValue = node.packedKnown ? Fmt.size(node.totalPacked) : ""
        case Self.ratioCol:
            cell.textField?.stringValue = entry?.ratio ?? ""
        case Self.dateCol:
            cell.textField?.stringValue = entry?.mtime ?? ""
        case Self.crcCol:
            cell.textField?.stringValue = node.isDir ? "" : (entry?.crc ?? "")
        case Self.lockCol:
            cell.textField?.stringValue = node.containsEncrypted ? "🔒" : ""
        default: break
        }
        return cell
    }

    private static func makeCell(for id: NSUserInterfaceItemIdentifier) -> NSTableCellView {
        let newCell = id == Self.nameCol ? NameCell() : NSTableCellView()
        newCell.identifier = id
        let tf = NSTextField(labelWithString: "")
        tf.translatesAutoresizingMaskIntoConstraints = false
        tf.lineBreakMode = .byTruncatingMiddle
        tf.font = .systemFont(ofSize: 12)
        newCell.addSubview(tf)
        newCell.textField = tf
        if id == Self.nameCol {
            let iv = NSImageView()
            iv.translatesAutoresizingMaskIntoConstraints = false
            newCell.addSubview(iv)
            newCell.imageView = iv
            NSLayoutConstraint.activate([
                iv.leadingAnchor.constraint(equalTo: newCell.leadingAnchor, constant: 2),
                iv.centerYAnchor.constraint(equalTo: newCell.centerYAnchor),
                iv.widthAnchor.constraint(equalToConstant: 16),
                iv.heightAnchor.constraint(equalToConstant: 16),
                tf.leadingAnchor.constraint(equalTo: iv.trailingAnchor, constant: 4),
            ])
        } else {
            tf.leadingAnchor.constraint(equalTo: newCell.leadingAnchor, constant: 4).isActive = true
            if id == Self.sizeCol || id == Self.packedCol || id == Self.ratioCol { tf.alignment = .right }
            if id == Self.lockCol { tf.alignment = .center }
            if id == Self.crcCol || id == Self.dateCol { tf.font = .monospacedDigitSystemFont(ofSize: 11, weight: .regular) }
        }
        NSLayoutConstraint.activate([
            tf.trailingAnchor.constraint(equalTo: newCell.trailingAnchor, constant: -4),
            tf.centerYAnchor.constraint(equalTo: newCell.centerYAnchor),
        ])
        return newCell
    }

    func outlineViewSelectionDidChange(_ notification: Notification) {
        syncSelection()
        if let panel = QLPreviewPanel.shared(), panel.isVisible, panel.dataSource === self {
            prepareQuickLook { panel.reloadData() }
        }
    }

    /// @witness ArchiveWindowBrowsingTests.testOpenFoldersStayOpenWhenTheWindowComesBack
    func outlineViewItemDidExpand(_ notification: Notification) {
        guard let node = notification.userInfo?["NSObject"] as? Node else { return }
        model.expanded.insert(node.path)
    }

    func outlineViewItemDidCollapse(_ notification: Notification) {
        guard let node = notification.userInfo?["NSObject"] as? Node else { return }
        model.expanded.remove(node.path)
    }

    /// @witness ArchiveWindowBrowsingTests.testTheNameColumnStaysFirst
    func outlineView(_ outlineView: NSOutlineView, shouldReorderColumn columnIndex: Int, toColumn newColumnIndex: Int) -> Bool {
        columnIndex > 0 && newColumnIndex > 0
    }

    /// @witness ArchiveWindowBrowsingTests.testADoubleClickOnADividerFitsTheWidestText
    func outlineView(_ outlineView: NSOutlineView, sizeToFitWidthOfColumn column: Int) -> CGFloat {
        let left = outlineView.rect(ofColumn: column).minX
        let rows = outlineView.rows(in: outlineView.visibleRect)
        let widths = (rows.lowerBound..<rows.upperBound).map { row in
            outlineView.frameOfCell(atColumn: column, row: row).minX - left
                + (outlineView.view(atColumn: column, row: row, makeIfNecessary: true)?.fittingSize.width ?? 0)
        }
        return widths.max() ?? 0
    }

    func outlineView(_ outlineView: NSOutlineView, sortDescriptorsDidChange oldDescriptors: [NSSortDescriptor]) {
        followSortOrder()
        model.applyFilter()
        reloadData()
    }
}

extension ArchiveOutlineController: NSMenuItemValidation {
    /// @witness ArchiveWindowBrowsingTests.testTheHeaderMenuShowsAndHidesTheColumns
    func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        if menuItem.action == #selector(toggleColumn(_:)), let id = menuItem.representedObject as? NSUserInterfaceItemIdentifier {
            menuItem.state = outline.tableColumn(withIdentifier: id)?.isHidden == true ? .off : .on
        }
        return true
    }
}
