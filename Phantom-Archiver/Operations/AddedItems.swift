import Foundation

extension Ops {
    private static func identity(of path: String) -> (id: any NSObjectProtocol, isFolder: Bool)? {
        let url = URL(fileURLWithPath: path).resolvingSymlinksInPath()
        guard let values = try? url.resourceValues(forKeys: [.fileResourceIdentifierKey, .isDirectoryKey]),
              let id = values.fileResourceIdentifier else { return nil }
        return (id, values.isDirectory ?? false)
    }

    /// @witness CompressOperationTests.testTheFolderHoldingTheArchiveIsFoundHoweverItIsNamed
    /// @witness CompressOperationTests.testTheSourcesStayWhenTheArchiveIsInsideThem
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
