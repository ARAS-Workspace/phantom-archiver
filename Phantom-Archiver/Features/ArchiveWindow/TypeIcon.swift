import AppKit
import UniformTypeIdentifiers

/// @witness TypeIconTests
@MainActor
enum TypeIcon {
    struct Kind: Equatable {
        let symbol: String
        let color: NSColor
    }

    static let kinds: [(type: UTType, kind: Kind)] = [
        (.image, Kind(symbol: "photo", color: .systemBlue)),
        (.movie, Kind(symbol: "film", color: .systemPurple)),
        (.audio, Kind(symbol: "music.note", color: .systemPink)),
        (.pdf, Kind(symbol: "doc.richtext", color: .systemRed)),
        (.sourceCode, Kind(symbol: "chevron.left.forwardslash.chevron.right", color: .systemOrange)),
        (.spreadsheet, Kind(symbol: "tablecells", color: .systemGreen)),
        (.presentation, Kind(symbol: "rectangle.on.rectangle", color: .systemOrange)),
        (.diskImage, Kind(symbol: "externaldrive", color: .systemGray)),
        (.archive, Kind(symbol: "archivebox", color: .systemBrown)),
        (.text, Kind(symbol: "doc.text", color: .secondaryLabelColor)),
    ]

    static let other = Kind(symbol: "doc", color: .secondaryLabelColor)

    /// @witness TypeIconTests.testEachFamilyHasItsSymbolAndColor
    static func kind(named name: String) -> Kind {
        guard let type = UTType(filenameExtension: (name as NSString).pathExtension) else { return other }
        return kinds.first { type.conforms(to: $0.type) }?.kind ?? other
    }

    private static var images: [String: NSImage] = [:]

    /// @witness TypeIconTests.testTheSymbolsAreTemplatesMadeOnce
    static func image(_ kind: Kind) -> NSImage {
        if let image = images[kind.symbol] { return image }
        let config = NSImage.SymbolConfiguration(pointSize: 12, weight: .regular)
        let image = NSImage(systemSymbolName: kind.symbol, accessibilityDescription: nil)?.withSymbolConfiguration(config) ?? NSImage()
        images[kind.symbol] = image
        return image
    }

    private static var tinted: [String: NSImage] = [:]

    private static let smallFolder: NSImage = {
        let image = NSWorkspace.shared.icon(for: .folder)
        image.size = NSSize(width: 16, height: 16)
        return image
    }()

    /// @witness ArchiveWindowColumnsTests.testTheRowsShowTheirTypesSymbolPlainOnASelection
    static func cellImage(for node: Node, selected: Bool) -> NSImage {
        if node.isDir { return smallFolder }
        let kind = kind(named: node.name)
        if selected { return image(kind) }
        if let image = tinted[kind.symbol] { return image }
        let image = image(kind).withSymbolConfiguration(NSImage.SymbolConfiguration(paletteColors: [kind.color])) ?? image(kind)
        tinted[kind.symbol] = image
        return image
    }

    /// @witness TypeIconTests.testAFolderKeepsTheSystemsIcon
    static func icon(for node: Node) -> (image: NSImage, tint: NSColor?) {
        node.isDir ? (NSWorkspace.shared.icon(for: .folder), nil) : icon(named: node.name)
    }

    /// @witness ArchiveWindowViewTests.testThePathBarGoesWhereItIsPressed
    static func icon(named name: String) -> (image: NSImage, tint: NSColor?) {
        let kind = kind(named: name)
        return (image(kind), kind.color)
    }
}

/// @witness ArchiveWindowBrowsingTests.testTheListShowsEachTypesSymbolWhiteOnASelection
/// @witness TypeIconTests.testANameCellTakesEachItemsColour
final class NameCell: NSTableCellView {
    var tint: NSColor? {
        didSet { applyTint() }
    }

    override var backgroundStyle: NSView.BackgroundStyle {
        didSet { applyTint() }
    }

    func show(_ icon: (image: NSImage, tint: NSColor?)) {
        imageView?.image = icon.image
        tint = icon.tint
    }

    private func applyTint() {
        imageView?.contentTintColor = backgroundStyle == .emphasized ? nil : tint
    }
}
