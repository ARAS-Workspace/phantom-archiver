#if DEBUG
import Foundation

@MainActor
enum PreviewArchives {
    static let path = "/Users/me/Desktop/Fotoğraflar 2025.zip"

    private static func entry(_ name: String, _ size: Int64, _ packed: Int64, crc: String) -> ArchiveEntry {
        ArchiveEntry(name: name, isDirectory: false, size: size, packedSize: packed,
                     ratio: "\(Int((Double(packed) / Double(size) * 100).rounded(.down)))%", mtime: "2025-07-14 18:42:10", crc: crc)
    }

    static let info = ArchiveInfo(path: path, kind: .other, details: "ZIP", entries: [
        ArchiveEntry(name: "Fotoğraflar 2025", isDirectory: true, mtime: "2025-07-14 18:45:02"),
        ArchiveEntry(name: "Fotoğraflar 2025/DCIM", isDirectory: true, mtime: "2025-07-14 18:44:51"),
        entry("Fotoğraflar 2025/DCIM/IMG_2038.HEIC", 3_145_728, 2_139_095, crc: "8F3A21C0"),
        entry("Fotoğraflar 2025/DCIM/IMG_2039.HEIC", 2_936_013, 1_996_489, crc: "1B7C04E9"),
        entry("Fotoğraflar 2025/DCIM/IMG_2040.MOV", 18_874_368, 17_930_650, crc: "C2D95F11"),
        entry("Fotoğraflar 2025/notlar.txt", 1_204, 618, crc: "5E0A9B37"),
    ], type: "zip")

    static func window(selecting selected: String? = "IMG_2038.HEIC", filter: String = "", showingInfo: Bool = false,
                       inside folder: String? = nil) -> ArchiveWindow {
        let model = ArchiveWindowModel(list: { _, _ in info }, size: { _ in 22_068_219 })
        let archive = ArchiveWindow(model: model)
        archive.open(path)
        if let folder, let node = model.node(at: folder) { archive.enter(node) }
        archive.list.outline.expandItem(nil, expandChildren: true)
        let outline = archive.list.outline
        if let row = (0..<outline.numberOfRows).first(where: { (outline.item(atRow: $0) as? Node)?.name == selected }) {
            outline.selectRowIndexes(IndexSet(integer: row), byExtendingSelection: false)
        }
        if !filter.isEmpty { archive.search(filter) }
        archive.list.syncSelection()
        archive.showsInspector = showingInfo
        return archive
    }

    static func columns() -> ArchiveWindow {
        let archive = window(selecting: nil)
        archive.model.viewMode = .columns
        archive.columns.reload()
        let browser = archive.columns.browser
        for (column, name) in ["Fotoğraflar 2025", "DCIM", "IMG_2038.HEIC"].enumerated() {
            let parent = column == 0 ? nil : browser.parentForItems(inColumn: column)
            let count = archive.columns.browser(browser, numberOfChildrenOfItem: parent)
            if let row = (0..<count).first(where: { (browser.item(atRow: $0, inColumn: column) as? Node)?.name == name }) {
                browser.selectRowIndexes([row], inColumn: column)
            }
        }
        archive.columns.syncSelection()
        return archive
    }

    static func empty() -> ArchiveWindow {
        ArchiveWindow(model: ArchiveWindowModel { _, _ in nil })
    }
}
#endif
