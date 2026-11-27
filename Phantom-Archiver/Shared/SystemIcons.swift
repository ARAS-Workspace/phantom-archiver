import AppKit
import UniformTypeIdentifiers

/// @witness SystemIconsTests
@MainActor
enum SystemIcons {
    private struct Key: Hashable {
        let type: UTType
        let side: CGFloat
    }

    private static var icons: [Key: NSImage] = [:]

    static func icon(for type: UTType, side: CGFloat) -> NSImage {
        let key = Key(type: type, side: side)
        if let icon = icons[key] { return icon }
        let icon = bitmaps(of: NSWorkspace.shared.icon(for: type), side: side)
        icons[key] = icon
        return icon
    }

    static func icon(ofType pathExtension: String, side: CGFloat) -> NSImage {
        icon(for: UTType(filenameExtension: pathExtension) ?? .data, side: side)
    }

    private static func bitmaps(of icon: NSImage, side: CGFloat) -> NSImage {
        let image = NSImage(size: NSSize(width: side, height: side))
        for scale in [1.0, 2.0] {
            var rect = NSRect(origin: .zero, size: image.size)
            let transform = NSAffineTransform()
            transform.scale(by: scale)
            guard let drawn = icon.cgImage(forProposedRect: &rect, context: nil, hints: [.ctm: transform]) else { continue }
            let bitmap = NSBitmapImageRep(cgImage: drawn)
            bitmap.size = image.size
            image.addRepresentation(bitmap)
        }
        return image
    }
}
