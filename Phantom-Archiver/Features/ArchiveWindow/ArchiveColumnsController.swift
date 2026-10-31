import AppKit
import Quartz
import UniformTypeIdentifiers

/// @witness ArchiveWindowColumnsTests
final class ArchiveColumnsController: NSViewController {
    let browser = NSBrowser()
    private(set) weak var archive: ArchiveWindow?
    let model: ArchiveWindowModel
    private var localization: LocalizationManager
    private var language: LocalizationManager.Language?

    init(archive: ArchiveWindow) {
        self.archive = archive
        model = archive.model
        localization = archive.localization
        super.init(nibName: nil, bundle: nil)
        setUpBrowser()
    }

    required init?(coder: NSCoder) { fatalError("ArchiveColumnsController is made in code") }

    override func loadView() {
        view = browser
    }

    private func setUpBrowser() {
        browser.setCellClass(ColumnCell.self)
        browser.delegate = self
        browser.target = self
        browser.action = #selector(selectionChanged)
        browser.doubleAction = #selector(doubleClicked)
        browser.sendsActionOnArrowKeys = true
        browser.isTitled = false
        browser.separatesColumns = true
        browser.hasHorizontalScroller = true
        browser.autohidesScroller = true
        browser.allowsMultipleSelection = true
        browser.allowsBranchSelection = true
        browser.allowsEmptySelection = true
        browser.columnResizingType = .userColumnResizing
        browser.minColumnWidth = 180
        browser.setDefaultColumnWidth(260)
    }

    /// @witness ArchiveWindowColumnsTests.testThePreviewColumnTellsAboutTheFile
    func applyLanguage(_ localization: LocalizationManager) {
        self.localization = localization
        guard language != localization.current else { return }
        language = localization.current
        reloadKeepingPath()
    }

    // MARK: Showing the archive

    /// @witness ArchiveWindowColumnsTests.testTheColumnsShowTheFolderAndASelectionReachesTheModel
    func reload() {
        browser.loadColumnZero()
        syncSelection()
    }

    private func reloadKeepingPath() {
        let path = browser.path()
        browser.loadColumnZero()
        browser.setPath(path)
        syncSelection()
    }

    /// @witness ArchiveWindowColumnsTests.testGoingUpSelectsTheFolderLeftInTheColumns
    func select(_ node: Node) {
        guard let row = model.folder.children.firstIndex(where: { $0 === node }) else { return }
        browser.selectRowIndexes([row], inColumn: 0)
        syncSelection()
    }

    func selectedNodes() -> [Node] {
        browser.selectionIndexPaths.compactMap { browser.item(at: $0) as? Node }
    }

    /// @witness ArchiveWindowColumnsTests.testTheColumnsShowTheFolderAndASelectionReachesTheModel
    @objc func selectionChanged() {
        syncSelection()
        if let panel = QLPreviewPanel.shared(), panel.isVisible, panel.delegate === self, let list = archive?.list {
            list.prepareQuickLook { panel.reloadData() }
        }
    }

    func syncSelection() {
        model.selection = selectedNodes()
    }

    /// @witness ArchiveWindowColumnsTests.testADoubleClickOpensAFileAndGoesIntoAFolder
    @objc func doubleClicked() {
        let nodes = selectedNodes()
        guard nodes.count == 1, let node = nodes.first else { return }
        if node.isDir { archive?.enter(node) } else { archive?.openItem(node) }
    }

    // MARK: Quick Look

    /// @witness ArchiveWindowColumnsTests.testQuickLookFindsTheColumnsInTheResponderChain
    override func acceptsPreviewPanelControl(_ panel: QLPreviewPanel!) -> Bool { true }
    override func beginPreviewPanelControl(_ panel: QLPreviewPanel!) { panel.dataSource = archive?.list; panel.delegate = self }
    override func endPreviewPanelControl(_ panel: QLPreviewPanel!) { panel.dataSource = nil; panel.delegate = nil }
}

extension ArchiveColumnsController: QLPreviewPanelDelegate {
    func previewPanel(_ panel: QLPreviewPanel!, handle event: NSEvent!) -> Bool {
        guard event.type == .keyDown, let key = event.charactersIgnoringModifiers?.unicodeScalars.first,
              [NSUpArrowFunctionKey, NSDownArrowFunctionKey, NSLeftArrowFunctionKey, NSRightArrowFunctionKey]
                  .contains(Int(key.value)) else { return false }
        browser.keyDown(with: event)
        return true
    }
}

extension ArchiveColumnsController: NSBrowserDelegate {
    func rootItem(for browser: NSBrowser) -> Any? { model.folder }

    func browser(_ browser: NSBrowser, numberOfChildrenOfItem item: Any?) -> Int {
        ((item as? Node) ?? model.folder).children.count
    }

    func browser(_ browser: NSBrowser, child index: Int, ofItem item: Any?) -> Any {
        ((item as? Node) ?? model.folder).children[index]
    }

    func browser(_ browser: NSBrowser, isLeafItem item: Any?) -> Bool { !((item as? Node)?.isDir ?? true) }

    func browser(_ browser: NSBrowser, objectValueForItem item: Any?) -> Any? { (item as? Node)?.name }

    /// @witness ArchiveWindowColumnsTests.testTheRowsShowTheirTypesSymbolPlainOnASelection
    func browser(_ browser: NSBrowser, willDisplayCell cell: Any, atRow row: Int, column: Int) {
        guard let cell = cell as? ColumnCell, let node = browser.item(atRow: row, inColumn: column) as? Node else { return }
        let selected = browser.selectedRowIndexes(inColumn: column)?.contains(row) ?? false
        cell.icon = TypeIcon.cellImage(for: node, selected: selected)
        cell.lineBreakMode = .byTruncatingMiddle
    }

    /// @witness ArchiveWindowColumnsTests.testThePreviewColumnTellsAboutTheFile
    func browser(_ browser: NSBrowser, previewViewControllerForLeafItem item: Any) -> NSViewController? {
        guard let node = item as? Node else { return nil }
        return ColumnPreview(node: node, localization: localization)
    }
}

/// @witness ArchiveWindowColumnsTests.testTheRowsShowTheirTypesSymbolPlainOnASelection
final class ColumnCell: NSTextFieldCell {
    var icon: NSImage?

    override func draw(withFrame cellFrame: NSRect, in controlView: NSView) {
        guard let icon else { return super.draw(withFrame: cellFrame, in: controlView) }
        let side: CGFloat = 16
        let place = NSRect(x: cellFrame.minX + 4, y: cellFrame.midY - side / 2, width: side, height: side)
        let color: NSColor = backgroundStyle == .emphasized ? .alternateSelectedControlTextColor : .labelColor
        let shown = icon.isTemplate ? Self.tinted(icon, color) : icon
        shown.draw(in: place, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
        var text = cellFrame
        text.origin.x += side + 8
        text.size.width -= side + 8
        super.draw(withFrame: text, in: controlView)
    }

    private static func tinted(_ image: NSImage, _ color: NSColor) -> NSImage {
        NSImage(size: image.size, flipped: false) { rect in
            image.draw(in: rect)
            color.set()
            rect.fill(using: .sourceAtop)
            return true
        }
    }
}

/// @witness ArchiveWindowColumnsTests.testThePreviewColumnTellsAboutTheFile
final class ColumnPreview: NSViewController {
    private let node: Node
    private let localization: LocalizationManager
    private let name = NSTextField(wrappingLabelWithString: "")
    private static let margin: CGFloat = 12

    init(node: Node, localization: LocalizationManager) {
        self.node = node
        self.localization = localization
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("ColumnPreview is made in code") }

    override func loadView() {
        name.stringValue = node.name
        name.font = .boldSystemFont(ofSize: 13)
        name.alignment = .center
        let views: [NSView] = [NSImageView(image: symbol()), name] + facts().map(fact)
        let stack = NSStackView(views: views)
        stack.orientation = .vertical
        stack.alignment = .centerX
        stack.spacing = 6
        stack.edgeInsets = NSEdgeInsets(top: 30, left: Self.margin, bottom: Self.margin, right: Self.margin)
        for view in views { view.widthAnchor.constraint(lessThanOrEqualTo: stack.widthAnchor, constant: -2 * Self.margin).isActive = true }
        view = stack
    }

    /// @witness ArchiveWindowColumnsTests.testLongNamesFitTheColumnsAndThePreview
    override func viewDidLayout() {
        super.viewDidLayout()
        let column = view.enclosingScrollView?.contentView.bounds.width ?? view.bounds.width
        let width = max(column - 2 * Self.margin, 80)
        guard name.preferredMaxLayoutWidth != width else { return }
        name.preferredMaxLayoutWidth = width
    }

    private func symbol() -> NSImage {
        let kind = TypeIcon.kind(named: node.name)
        let config = NSImage.SymbolConfiguration(pointSize: 56, weight: .light).applying(.init(paletteColors: [kind.color]))
        return NSImage(systemSymbolName: kind.symbol, accessibilityDescription: nil)?.withSymbolConfiguration(config) ?? NSImage()
    }

    /// @witness ArchiveWindowColumnsTests.testThePreviewColumnTellsAboutTheFile
    func facts() -> [String] {
        let loc = localization
        var facts: [String] = []
        if let type = UTType(filenameExtension: (node.name as NSString).pathExtension)?.localizedDescription { facts.append(type) }
        facts.append(loc.t("inspector_size") + ": " + Fmt.size(node.totalSize))
        facts.append(loc.t("inspector_packed_size") + ": " + Fmt.size(node.totalPacked))
        if let date = node.entry?.mtime, !date.isEmpty { facts.append(loc.t("inspector_modified") + ": " + date) }
        return facts
    }

    private func fact(_ text: String) -> NSView {
        let field = NSTextField(labelWithString: text)
        field.font = .systemFont(ofSize: 11)
        field.textColor = .secondaryLabelColor
        field.lineBreakMode = .byTruncatingMiddle
        return field
    }
}
