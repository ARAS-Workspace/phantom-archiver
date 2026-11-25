import AppKit
import UniformTypeIdentifiers

/// @witness SystemIconsTests
@MainActor
enum SystemIcons {
    private static var icons: [UTType: NSImage] = [:]

    static func icon(for type: UTType) -> NSImage {
        if let icon = icons[type] { return icon }
        let icon = NSWorkspace.shared.icon(for: type)
        icons[type] = icon
        return icon
    }

    static func icon(ofType pathExtension: String) -> NSImage {
        icon(for: UTType(filenameExtension: pathExtension) ?? .data)
    }
}
