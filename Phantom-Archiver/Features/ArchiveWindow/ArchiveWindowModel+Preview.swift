import Foundation

/// @witness ArchiveWindowPreviewTests
extension ArchiveWindowModel {
    struct PreviewRow: Equatable {
        let label: String
        let value: String
    }

    enum PreviewIcon: Equatable {
        case archive(String), folder, file(String), several
    }

    struct Preview: Equatable {
        let icon: PreviewIcon
        let title: String
        let rows: [PreviewRow]
        let extracts: [Command]
    }

    /// @witness ArchiveWindowPreviewTests.testWithNothingSelectedTheArchiveIsShown
    /// @witness ArchiveWindowPreviewTests.testWithNothingSelectedTheFolderShownIsShown
    func preview(_ loc: LocalizationManager) -> Preview? {
        guard info != nil else { return nil }
        let selected: [Command] = [.extractSelectedHere, .extractSelectedTo]
        switch selection.count {
        case 0 where folder.parent == nil:
            return Preview(icon: .archive(title ?? ""), title: title ?? "", rows: archiveRows(loc), extracts: [.extractHere, .extractTo])
        case 0:
            return Preview(icon: .folder, title: folder.name, rows: rows(of: folder, loc), extracts: [])
        case 1:
            let node = selection[0]
            return Preview(icon: node.isDir ? .folder : .file(node.name), title: node.name, rows: rows(of: node, loc), extracts: selected)
        default:
            return Preview(icon: .several, title: loc.t("inspector_selected_count", selection.count), rows: severalRows(loc),
                           extracts: selected)
        }
    }

    /// @witness ArchiveWindowPreviewTests.testTheArchivesFacts
    /// @witness ArchiveWindowPreviewTests.testTheDisksSizeIsReadAsTheModelIsGiven
    /// @witness ArchiveWindowPreviewTests.testAnEncryptedArchiveSaysSo
    func archiveRows(_ loc: LocalizationManager) -> [PreviewRow] {
        guard let info, let archivePath else { return [] }
        let onDisk = size(archivePath) ?? 0
        return [
            PreviewRow(label: loc.t("inspector_location"), value: location ?? ""),
            PreviewRow(label: loc.t("inspector_archive_size"), value: Fmt.size(onDisk)),
            PreviewRow(label: loc.t("inspector_format"), value: format(info, loc)),
            PreviewRow(label: loc.t("inspector_files"), value: String(info.fileCount)),
            PreviewRow(label: loc.t("inspector_folders"), value: String(root.folderCount)),
            PreviewRow(label: loc.t("inspector_total_size"), value: Fmt.size(info.totalSize)),
            PreviewRow(label: loc.t("inspector_packed_size"), value: packed(info.totalPacked, of: info.totalSize, loc)),
            PreviewRow(label: loc.t("inspector_encrypted"), value: info.hasEncryptedFiles ? loc.t("yes") : loc.t("no")),
        ]
    }

    /// @witness ArchiveWindowPreviewTests.testOneEntrysFacts
    private func rows(of node: Node, _ loc: LocalizationManager) -> [PreviewRow] {
        var rows = [PreviewRow(label: loc.t("inspector_size"), value: Fmt.size(node.totalSize))]
        if node.packedKnown {
            rows.append(PreviewRow(label: loc.t("inspector_packed_size"), value: packed(node.totalPacked, of: node.totalSize, loc)))
        }
        if let entry = node.entry, !node.isDir {
            if !entry.mtime.isEmpty { rows.append(PreviewRow(label: loc.t("inspector_modified"), value: entry.mtime)) }
            if !entry.crc.isEmpty { rows.append(PreviewRow(label: "CRC32", value: entry.crc)) }
        }
        rows.append(PreviewRow(label: loc.t("inspector_encrypted"), value: node.containsEncrypted ? loc.t("yes") : loc.t("no")))
        return rows
    }

    /// @witness ArchiveWindowPreviewTests.testSeveralEntriesFacts
    private func severalRows(_ loc: LocalizationManager) -> [PreviewRow] {
        let outermost = Self.outermost(selection)
        let size = outermost.reduce(0) { $0 + $1.totalSize }
        let packedSize = outermost.reduce(0) { $0 + $1.totalPacked }
        var rows = [PreviewRow(label: loc.t("inspector_size"), value: Fmt.size(size))]
        if outermost.allSatisfy(\.packedKnown) {
            rows.append(PreviewRow(label: loc.t("inspector_packed_size"), value: packed(packedSize, of: size, loc)))
        }
        let dates = selection.compactMap { $0.entry?.mtime }.filter { !$0.isEmpty }.sorted()
        if let first = dates.first, let last = dates.last {
            rows.append(PreviewRow(label: loc.t("inspector_modified"), value: first == last ? first : "\(first) – \(last)"))
        }
        return rows
    }

    /// @witness ArchiveWindowPreviewTests.testTheDisksSizeAndAShareRoundedDown
    /// @witness ArchiveWindowPreviewTests.testTheFactsFollowTheLanguage
    private func packed(_ packed: Int64, of size: Int64, _ loc: LocalizationManager) -> String {
        guard size > 0 else { return Fmt.size(packed) }
        return "\(Fmt.size(packed)) (\(loc.t("progress_percent", OperationProgress.percent(Double(packed) / Double(size)))))"
    }
}
