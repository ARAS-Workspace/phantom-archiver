import AppKit
import Quartz
import UniformTypeIdentifiers

/// The archive window's list, an AppKit island in its SwiftUI content: the tree of the archive's entries in its
/// columns, sorted and filtered as the model says, the selection the model reads, the context menu, Return, Space and
/// double-click, drops onto it, drags out of it as file promises, and the Quick Look panel, which finds it in the
/// responder chain after the list. Its texts come in the language the representable gives it.
final class ArchiveOutlineController: NSViewController {
    let outline = ArchiveOutlineView()
    private let scroll = NSScrollView()
    /// The window the list belongs to, which runs its commands
    private(set) weak var archive: ArchiveWindow?
    let model: ArchiveWindowModel
    private var language: LocalizationManager.Language?
    var previewURLs: [URL] = []
    let promiseQueue: OperationQueue = {
        let queue = OperationQueue(); queue.maxConcurrentOperationCount = 1; return queue
    }()
    // Drag-to-Finder session (the question is asked once, the items are extracted in one go)
    var dragNodes: [Node] = []
    /// The folder the drop being dragged over would move the items into, "" for the top
    var dropFolder: String?
    var dragDecision: Bool?
    /// What to do with the dragged items already at the destination, asked with the drag's first promise.
    var dragOverwrite: Dialogs.OverwriteMode?
    var dragTempDir: String?
    var dragExtracted = false
    var dragExtractOK = false
    var dragPending = 0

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

    /// The archive's tree: its columns, sorting, keys, double-click, and drags in and out, in a scroll view.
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
        // A test run leaves the columns and sort order the user's windows saved as they were
        if !UnseenWindows.isOn {
            outline.autosaveName = "ArchiveOutline"
            outline.autosaveTableColumns = true
        }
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
        outline.registerForDraggedTypes([.fileURL, .archiveItem])
        outline.setDraggingSourceOperationMask(.copy, forLocal: false)
        outline.setDraggingSourceOperationMask(.move, forLocal: true)

        scroll.documentView = outline
        scroll.hasVerticalScroller = true
        scroll.hasHorizontalScroller = true
        scroll.autohidesScrollers = true
    }

    /// The column titles and the context menu in `localization`'s language, once for each language.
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
        outline.menu = MenuSpec.menu("", MenuSpec.archiveContextMenu(loc: localization), appTarget: nil, recent: nil)
    }

    // MARK: Showing the archive

    /// Shows the archive the model has listed now, its one folder open when it holds nothing else.
    func reload() {
        outline.reloadData()
        if model.root.children.count == 1, let only = model.root.children.first, only.isDir {
            outline.expandItem(only)
        }
        syncSelection()
    }

    func reloadData() {
        outline.reloadData()
        syncSelection()
    }

    /// Opens the folders holding the items at `paths` and selects them.
    func reveal(_ paths: [String]) {
        var all: [Node] = []
        model.root.flatten(into: &all)
        let nodes = all.filter { paths.contains($0.path) }
        for node in nodes {
            var folders: [Node] = []
            var parent = node.parent
            while let folder = parent, !folder.path.isEmpty { folders.insert(folder, at: 0); parent = folder.parent }
            folders.forEach { outline.expandItem($0) }
        }
        // The list tells the model of its selection as it changes (outlineViewSelectionDidChange)
        outline.selectRowIndexes(IndexSet(nodes.map { outline.row(forItem: $0) }.filter { $0 >= 0 }), byExtendingSelection: false)
    }

    func selectedNodes() -> [Node] {
        outline.selectedRowIndexes.compactMap { outline.item(atRow: $0) as? Node }
    }

    /// The model reads the selection the list has now.
    func syncSelection() {
        model.selection = selectedNodes()
    }

    @objc private func doubleClicked() {
        let row = outline.clickedRow
        guard row >= 0, let node = outline.item(atRow: row) as? Node else { return }
        if node.isDir {
            if outline.isItemExpanded(node) { outline.collapseItem(node) } else { outline.expandItem(node) }
        } else {
            archive?.openItem(node)
        }
    }

    // MARK: Quick Look

    override func acceptsPreviewPanelControl(_ panel: QLPreviewPanel!) -> Bool { true }
    override func beginPreviewPanelControl(_ panel: QLPreviewPanel!) { panel.dataSource = self; panel.delegate = self }
    override func endPreviewPanelControl(_ panel: QLPreviewPanel!) { panel.dataSource = nil; panel.delegate = nil }
}

extension ArchiveOutlineController: NSOutlineViewDataSource, NSOutlineViewDelegate {
    func outlineView(_ outlineView: NSOutlineView, numberOfChildrenOfItem item: Any?) -> Int {
        if let f = model.filtered { return item == nil ? f.count : 0 }
        return ((item as? Node) ?? model.root).children.count
    }
    func outlineView(_ outlineView: NSOutlineView, child index: Int, ofItem item: Any?) -> Any {
        if let f = model.filtered { return f[index] }
        return ((item as? Node) ?? model.root).children[index]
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
            cell.imageView?.image = Self.icon(for: node)
        case Self.sizeCol:
            cell.textField?.stringValue = Fmt.size(node.totalSize)
        case Self.packedCol:
            cell.textField?.stringValue = Fmt.size(node.totalPacked)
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

    /// A cell for column `id`: its text, and for the name column the item's icon before it.
    private static func makeCell(for id: NSUserInterfaceItemIdentifier) -> NSTableCellView {
        let newCell = NSTableCellView()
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

    private static var iconCache: [String: NSImage] = [:]
    private static func icon(for node: Node) -> NSImage {
        if node.isDir { return NSWorkspace.shared.icon(for: .folder) }
        let ext = (node.name as NSString).pathExtension.lowercased()
        if let cached = iconCache[ext] { return cached }
        let img: NSImage
        if let utType = UTType(filenameExtension: ext) {
            img = NSWorkspace.shared.icon(for: utType)
        } else {
            img = NSWorkspace.shared.icon(for: .data)
        }
        iconCache[ext] = img
        return img
    }

    func outlineViewSelectionDidChange(_ notification: Notification) {
        syncSelection()
        if let panel = QLPreviewPanel.shared(), panel.isVisible, panel.dataSource === self {
            prepareQuickLook { panel.reloadData() }
        }
    }

    func outlineView(_ outlineView: NSOutlineView, sortDescriptorsDidChange oldDescriptors: [NSSortDescriptor]) {
        guard let descriptor = outlineView.sortDescriptors.first, let key = descriptor.key else { return }
        model.sort(by: key, ascending: descriptor.ascending)
        model.applyFilter()
        reloadData()
    }
}
