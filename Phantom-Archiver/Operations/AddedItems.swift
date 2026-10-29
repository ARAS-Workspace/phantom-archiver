import Foundation

/// Whether the items chosen for a new archive hold it.
extension Ops {
    /// A file's identity on its volume, whatever the Unicode form of its name or the links on the way to it, and whether
    /// it is a folder; nil for a path that names nothing.
    private static func identity(of path: String) -> (id: any NSObjectProtocol, isFolder: Bool)? {
        let url = URL(fileURLWithPath: path).resolvingSymlinksInPath()
        guard let values = try? url.resourceValues(forKeys: [.fileResourceIdentifierKey, .isDirectoryKey]),
              let id = values.fileResourceIdentifier else { return nil }
        return (id, values.isDirectory ?? false)
    }

    /// The folder among `items` that holds the archive at `archive`, however deep. The folders above the archive are
    /// known first, and only the items that are folders are looked at, each once: a drop of thousands of files spent
    /// seconds here on the main thread when every item was compared with every folder above.
    static func folder(holding archive: String, among items: [String]) -> String? {
        var ancestors: [any NSObjectProtocol] = []
        var parent = URL(fileURLWithPath: archive).resolvingSymlinksInPath().deletingLastPathComponent()
        while parent.path != "/" {
            if let id = identity(of: parent.path)?.id { ancestors.append(id) }
            parent = parent.deletingLastPathComponent()
        }
        return items.first { item in
            guard let found = identity(of: item), found.isFolder else { return false }
            return ancestors.contains { $0.isEqual(found.id) }
        }
    }
}
