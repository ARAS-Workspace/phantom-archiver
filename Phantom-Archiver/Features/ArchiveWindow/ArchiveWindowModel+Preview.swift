import Foundation

/// @witness ArchiveWindowPreviewTests
extension ArchiveWindowModel {
    struct PreviewRow: Equatable {
        let label: String
        let value: String
    }

    /// @witness ArchiveWindowPreviewTests.testTheArchivesFacts
    /// @witness ArchiveWindowPreviewTests.testTheDisksSizeIsReadAsTheModelIsGiven
    /// @witness ArchiveWindowPreviewTests.testAnEncryptedArchiveSaysSo
    func archiveRows(_ loc: LocalizationManager) -> [PreviewRow] {
        guard let info, let archivePath else { return [] }
        let onDisk = size(archivePath) ?? 0
        let folders = info.entries.count - info.fileCount
        return [
            PreviewRow(label: loc.t("inspector_location"), value: location ?? ""),
            PreviewRow(label: loc.t("inspector_archive_size"), value: Fmt.size(onDisk)),
            PreviewRow(label: loc.t("inspector_format"), value: format(info, loc)),
            PreviewRow(label: loc.t("inspector_files"), value: String(info.fileCount)),
            PreviewRow(label: loc.t("inspector_folders"), value: String(folders)),
            PreviewRow(label: loc.t("inspector_total_size"), value: Fmt.size(info.totalSize)),
            PreviewRow(label: loc.t("inspector_packed_size"), value: packed(info.totalPacked, of: info.totalSize, loc)),
            PreviewRow(label: loc.t("inspector_encrypted"), value: info.hasEncryptedFiles ? loc.t("yes") : loc.t("no")),
        ]
    }

    /// @witness ArchiveWindowPreviewTests.testOneEntrysFacts
    /// @witness ArchiveWindowPreviewTests.testSeveralEntriesFacts
    func selectionFacts(_ loc: LocalizationManager) -> (title: String, rows: [PreviewRow])? {
        guard !selection.isEmpty else { return nil }
        if selection.count == 1, let node = selection.first {
            var rows = [
                PreviewRow(label: loc.t("inspector_size"), value: Fmt.size(node.totalSize)),
                PreviewRow(label: loc.t("inspector_packed_size"), value: packed(node.totalPacked, of: node.totalSize, loc)),
            ]
            if let entry = node.entry, !node.isDir {
                if !entry.mtime.isEmpty { rows.append(PreviewRow(label: loc.t("inspector_modified"), value: entry.mtime)) }
                if !entry.crc.isEmpty { rows.append(PreviewRow(label: "CRC32", value: entry.crc)) }
            }
            rows.append(PreviewRow(label: loc.t("inspector_encrypted"), value: node.containsEncrypted ? loc.t("yes") : loc.t("no")))
            return (node.name, rows)
        }
        let outermost = Self.outermost(selection)
        let size = outermost.reduce(0) { $0 + $1.totalSize }
        let packedSize = outermost.reduce(0) { $0 + $1.totalPacked }
        return (loc.t("inspector_selected_count", selection.count), [
            PreviewRow(label: loc.t("inspector_size"), value: Fmt.size(size)),
            PreviewRow(label: loc.t("inspector_packed_size"), value: packed(packedSize, of: size, loc)),
        ])
    }

    /// @witness ArchiveWindowPreviewTests.testTheDisksSizeAndAShareRoundedDown
    /// @witness ArchiveWindowPreviewTests.testTheFactsFollowTheLanguage
    private func packed(_ packed: Int64, of size: Int64, _ loc: LocalizationManager) -> String {
        guard size > 0 else { return Fmt.size(packed) }
        return "\(Fmt.size(packed)) (\(loc.t("progress_percent", OperationProgress.percent(Double(packed) / Double(size)))))"
    }
}
