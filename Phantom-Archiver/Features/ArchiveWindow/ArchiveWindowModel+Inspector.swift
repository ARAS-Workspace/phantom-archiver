import Foundation

/// What the info panel shows: the archive's facts, and the selection's, read in a given language.
extension ArchiveWindowModel {
    /// A line of the panel: what it says, and its value.
    struct InspectorRow: Equatable {
        let label: String
        let value: String
    }

    /// The archive's facts: where it is, its size on the disk, its format, its files and folders, their size and the
    /// size they are packed to, and whether anything in it is encrypted. None without an archive.
    func archiveRows(_ loc: LocalizationManager) -> [InspectorRow] {
        guard let info, let archivePath else { return [] }
        let onDisk = ((try? FileManager.default.attributesOfItem(atPath: archivePath))?[.size] as? Int64) ?? 0
        let folders = info.entries.count - info.fileCount
        return [
            InspectorRow(label: loc.t("inspector_location"), value: subtitle ?? ""),
            InspectorRow(label: loc.t("inspector_archive_size"), value: Fmt.size(onDisk)),
            InspectorRow(label: loc.t("inspector_format"), value: format(info, loc)),
            InspectorRow(label: loc.t("inspector_files"), value: String(info.fileCount)),
            InspectorRow(label: loc.t("inspector_folders"), value: String(folders)),
            InspectorRow(label: loc.t("inspector_total_size"), value: Fmt.size(info.totalSize)),
            InspectorRow(label: loc.t("inspector_packed_size"), value: packed(info.totalPacked, of: info.totalSize, loc)),
            InspectorRow(label: loc.t("inspector_encrypted"), value: info.hasEncryptedFiles ? loc.t("yes") : loc.t("no")),
        ]
    }

    /// The selection's title and facts: one entry's name and its size, packed size, date, CRC and encryption; several
    /// entries' number and their size, a file inside a selected folder counted once. Nil without a selection.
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

    /// "612 KB (68%)", "612 KB (%68)": the packed size and its share of the size, rounded down, as the language writes
    /// a percentage; the packed size alone for an empty one.
    private func packed(_ packed: Int64, of size: Int64, _ loc: LocalizationManager) -> String {
        guard size > 0 else { return Fmt.size(packed) }
        return "\(Fmt.size(packed)) (\(loc.t("progress_percent", OperationProgress.percent(Double(packed) / Double(size)))))"
    }
}
