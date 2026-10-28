import Foundation
import Observation

/// What an archive window shows, without its window: the archive (its path, its listing and the password that opened
/// it), the tree of its entries, the filter and the order, the selection, the title and the status line, and which of
/// the window's commands it allows. The listing is given: Ops.listInteractive for the app, which asks for a password;
/// so is the archive's size on the disk, read from the file for the app.
@MainActor
@Observable
final class ArchiveWindowModel {
    private(set) var archivePath: String?
    private(set) var info: ArchiveInfo?
    var password: String?
    private(set) var root = Node(name: "", path: "", isDir: true)
    /// The entries the filter finds, each by its whole path; nil without a filter
    private(set) var filtered: [Node]?
    /// What the search field holds, trimmed
    var filterText = ""
    private(set) var sortKey = "name"
    private(set) var sortAscending = true
    /// The entries selected in the list
    var selection: [Node] = []
    @ObservationIgnored private let list: (String, inout String?) -> ArchiveInfo?
    @ObservationIgnored let size: (String) -> Int64?

    init(list: @escaping (String, inout String?) -> ArchiveInfo? = ArchiveWindowModel.listAsking,
         size: @escaping (String) -> Int64? = ArchiveWindowModel.sizeOnDisk) {
        self.list = list
        self.size = size
    }

    /// The app's listing, which asks for a password.
    nonisolated static func listAsking(_ path: String, _ password: inout String?) -> ArchiveInfo? {
        Ops.listInteractive(archive: path, password: &password)
    }

    nonisolated static func sizeOnDisk(_ path: String) -> Int64? {
        (try? FileManager.default.attributesOfItem(atPath: path))?[.size] as? Int64
    }

    /// The archive to show next, its password not known yet; reload() lists it.
    func open(_ path: String) {
        archivePath = path
        password = nil
    }

    /// Lists the archive again: whether it opened. One that does not leaves the window as it was, empty when nothing was
    /// open.
    func reload() -> Bool {
        guard let path = archivePath else { return false }
        guard let info = list(path, &password) else {
            if self.info == nil { archivePath = nil }
            return false
        }
        self.info = info
        root = Node.buildTree(info.entries)
        root.sortRecursively(key: sortKey, ascending: sortAscending)
        applyFilter()
        return true
    }

    /// Lets go of the archive, its password, tree, filter and selection: the window as it came up.
    func close() {
        archivePath = nil
        info = nil
        password = nil
        root = Node(name: "", path: "", isDir: true)
        filterText = ""
        filtered = nil
        selection = []
    }

    func applyFilter() {
        if filterText.isEmpty {
            filtered = nil
        } else {
            var all: [Node] = []
            root.flatten(into: &all)
            filtered = all.filter { Self.matches($0.path, filterText) }
                .sorted { Node.compare($0, $1, key: sortKey, ascending: sortAscending) }
        }
    }

    func sort(by key: String, ascending: Bool) {
        sortKey = key
        sortAscending = ascending
        root.sortRecursively(key: sortKey, ascending: sortAscending)
    }

    /// Whether `path` holds `text` whatever the case, by the default rules or by Turkish ones, in any language and
    /// region: "istanbul" finds "İstanbul", and "I" finds "ılık" as well as "IRMAK".
    static func matches(_ path: String, _ text: String) -> Bool {
        path.range(of: text, options: .caseInsensitive) != nil
            || path.range(of: text, options: .caseInsensitive, locale: turkish) != nil
    }

    private static let turkish = Locale(identifier: "tr")

    // MARK: Texts

    /// The archive's name, the window's title.
    var title: String? { archivePath.map { ($0 as NSString).lastPathComponent } }

    /// The name of the archive's folder, the window's subtitle.
    var subtitle: String? { archivePath.map { (($0 as NSString).deletingLastPathComponent as NSString).lastPathComponent } }

    /// The archive's folder, "~/Desktop" in the user's home.
    var location: String? { archivePath.map { AppInfo.abbreviate(($0 as NSString).deletingLastPathComponent) } }

    /// The line at the bottom: the selection, the filter's matches or the archive's size, then its format and flags.
    func status(_ loc: LocalizationManager) -> String {
        guard let info else { return loc.t("status_no_archive") }
        var parts: [String] = []
        if !selection.isEmpty {
            let size = Self.outermost(selection).reduce(0) { $0 + $1.totalSize }
            parts.append(loc.t("status_selection", selection.count, Fmt.size(size)))
        } else if let filtered {
            parts.append(loc.t("status_matches", filtered.count))
        } else {
            parts.append(loc.t("status_summary", info.fileCount, Fmt.size(info.totalSize), Fmt.size(info.totalPacked)))
        }
        parts.append(format(info, loc))
        return parts.joined(separator: "   •   ")
    }

    /// The archive's format and its flags in the app's words: "7z, solid", "RAR, encrypted headers".
    func format(_ info: ArchiveInfo, _ loc: LocalizationManager) -> String {
        var det = info.details
        if info.headersEncrypted, !det.contains("encrypted headers") { det += ", encrypted headers" }
        det = det.replacingOccurrences(of: "encrypted headers", with: loc.t("status_flag_encrypted_headers"))
            .replacingOccurrences(of: "solid", with: loc.t("status_flag_solid"))
            .replacingOccurrences(of: "volume", with: loc.t("status_flag_volume"))
        if info.hasEncryptedFiles && !info.headersEncrypted { det += loc.t("status_flag_encrypted_files") }
        return det
    }

    // MARK: Commands

    func canPerform(_ command: Command) -> Bool {
        switch command {
        case .openArchive, .newArchive:
            return true
        case .extractHere, .extractToFolder, .extractTo, .testArchive, .showInfo:
            return info != nil
        case .addFiles:
            return info == nil || info?.supportsModification == true
        case .deleteSelected:
            return info?.supportsModification == true && !selection.isEmpty
        case .extractSelectedHere, .extractSelectedTo, .openSelected:
            return info != nil && !selection.isEmpty
        case .quickLook:
            return info != nil && selection.contains { !$0.isDir }
        case .expandAll, .collapseAll, .refresh, .revealArchive, .closeArchive:
            return info != nil
        case .showAbout, .checkForUpdates, .showSettings, .showAssociations, .installQuickActions, .openHelp, .openReleaseNotes:
            // The app's, sent to the app delegate
            return false
        }
    }

    // MARK: Selection

    /// The nodes no other one of `nodes` holds: a file inside a selected folder is in the folder already.
    static func outermost(_ nodes: [Node]) -> [Node] {
        let dirs = nodes.filter { $0.isDir }.map { $0.path + "/" }
        return nodes.filter { node in !dirs.contains { node.path.hasPrefix($0) } }
    }

    static func paths(for nodes: [Node]) -> [String] { outermost(nodes).map { $0.path } }

    /// The path of a selected file that is also a folder's path in `root`, the folder not selected with it: 7-Zip
    /// deletes by name, and the file's name takes the folder and everything in it too. nil when there is none.
    static func sharedName(among nodes: [Node], in root: Node) -> String? {
        var all: [Node] = []
        root.flatten(into: &all)
        let folders = Set(all.filter(\.isDir).map(\.path))
        let chosenFolders = Set(nodes.filter(\.isDir).map(\.path))
        return nodes.first { !$0.isDir && folders.contains($0.path) && !chosenFolders.contains($0.path) }?.path
    }

    /// Where 7-Zip writes `node` when it extracts it into `folder`: its name without empty, "." and ".." parts, which
    /// 7-Zip takes out. Joined as it was, a name such as "dir/../../x.txt" pointed outside the folder, at a local file
    /// that opening, Quick Look and a drag then took for the archive's item.
    nonisolated static func extracted(_ node: Node, in folder: String) -> String {
        let parts = node.path.split(separator: "/").map(String.init).filter { $0 != "." && $0 != ".." }
        return (folder as NSString).appendingPathComponent(parts.joined(separator: "/"))
    }
}
