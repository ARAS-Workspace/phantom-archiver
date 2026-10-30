import Foundation

/// @witness ArchiveWindowInspectorTests
extension ArchiveWindowModel {
    struct InspectorRow: Equatable {
        let label: String
        let value: String
    }

    /// @witness ArchiveWindowInspectorTests.testTheArchivesFacts
    /// @witness ArchiveWindowInspectorTests.testTheDisksSizeIsReadAsTheModelIsGiven
    /// @witness ArchiveWindowInspectorTests.testAnEncryptedArchiveSaysSo
    func archiveRows(_ loc: LocalizationManager) -> [InspectorRow] {
        guard let info, let archivePath else { return [] }
        let onDisk = size(archivePath) ?? 0
        let folders = info.entries.count - info.fileCount
        return [
            InspectorRow(label: loc.t("inspector_location"), value: location ?? ""),
            InspectorRow(label: loc.t("inspector_archive_size"), value: Fmt.size(onDisk)),
            InspectorRow(label: loc.t("inspector_format"), value: format(info, loc)),
            InspectorRow(label: loc.t("inspector_files"), value: String(info.fileCount)),
            InspectorRow(label: loc.t("inspector_folders"), value: String(folders)),
            InspectorRow(label: loc.t("inspector_total_size"), value: Fmt.size(info.totalSize)),
            InspectorRow(label: loc.t("inspector_packed_size"), value: packed(info.totalPacked, of: info.totalSize, loc)),
            InspectorRow(label: loc.t("inspector_encrypted"), value: info.hasEncryptedFiles ? loc.t("yes") : loc.t("no")),
        ]
    }

    /// @witness ArchiveWindowInspectorTests.testOneEntrysFacts
    /// @witness ArchiveWindowInspectorTests.testSeveralEntriesFacts
    func selectionFacts(_ loc: LocalizationManager) -> (title: String, rows: [InspectorRow])? {
        guard !selection.isEmpty else { return nil }
        if selection.count == 1, let node = selection.first {
            var rows = [
                InspectorRow(label: loc.t("inspector_size"), value: Fmt.size(node.totalSize)),
                InspectorRow(label: loc.t("inspector_packed_size"), value: packed(node.totalPacked, of: node.totalSize, loc)),
            ]
            if let entry = node.entry, !node.isDir {
                if !entry.mtime.isEmpty { rows.append(InspectorRow(label: loc.t("inspector_modified"), value: entry.mtime)) }
                if !entry.crc.isEmpty { rows.append(InspectorRow(label: "CRC32", value: entry.crc)) }
            }
            rows.append(InspectorRow(label: loc.t("inspector_encrypted"), value: node.containsEncrypted ? loc.t("yes") : loc.t("no")))
            return (node.name, rows)
        }
        let outermost = Self.outermost(selection)
        let size = outermost.reduce(0) { $0 + $1.totalSize }
        let packedSize = outermost.reduce(0) { $0 + $1.totalPacked }
        return (loc.t("inspector_selected_count", selection.count), [
            InspectorRow(label: loc.t("inspector_size"), value: Fmt.size(size)),
            InspectorRow(label: loc.t("inspector_packed_size"), value: packed(packedSize, of: size, loc)),
        ])
    }

    /// @witness ArchiveWindowInspectorTests.testTheDisksSizeAndAShareRoundedDown
    /// @witness ArchiveWindowInspectorTests.testTheFactsFollowTheLanguage
    private func packed(_ packed: Int64, of size: Int64, _ loc: LocalizationManager) -> String {
        guard size > 0 else { return Fmt.size(packed) }
        return "\(Fmt.size(packed)) (\(loc.t("progress_percent", OperationProgress.percent(Double(packed) / Double(size)))))"
    }
}
