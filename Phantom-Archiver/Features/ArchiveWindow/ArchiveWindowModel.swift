import Foundation
import Observation

/// @witness ArchiveWindowModelTests
/// @witness ArchiveWindowBrowsingTests
@MainActor
@Observable
final class ArchiveWindowModel {
    private(set) var archivePath: String?
    private(set) var info: ArchiveInfo?
    var password: String?
    private(set) var passwordAccepted = false
    private(set) var root = Node(name: "", path: "", isDir: true)
    private(set) var filtered: [Node]?
    /// @witness ArchiveWindowModelTests.testTheFilterAndTheOrder
    /// @witness ArchiveWindowBrowsingTests.testTheFilterListsMatchingPaths
    var filterText = ""
    private(set) var sortKey = "name"
    private(set) var sortAscending = true
    var selection: [Node] = []
    /// @witness ArchiveWindowBrowsingTests.testOpenFoldersStayOpenWhenTheWindowComesBack
    var expanded: Set<String> = []
    private(set) var folderPath = ""
    private(set) var back: [String] = []
    private(set) var forward: [String] = []
    private(set) var origin: Origin?
    @ObservationIgnored private var selectionBeforeSearch: [String] = []
    @ObservationIgnored private var folders: [[UInt8]: Node] = [:]
    @ObservationIgnored private let list: (String, inout String?) -> ArchiveInfo?
    @ObservationIgnored let size: (String) -> Int64?

    init(list: @escaping (String, inout String?) -> ArchiveInfo? = ArchiveWindowModel.listAsking,
         size: @escaping (String) -> Int64? = ArchiveWindowModel.sizeOnDisk) {
        self.list = list
        self.size = size
    }

    nonisolated static func listAsking(_ path: String, _ password: inout String?) -> ArchiveInfo? {
        Ops.listInteractive(archive: path, password: &password)
    }

    nonisolated static func sizeOnDisk(_ path: String) -> Int64? {
        (try? FileManager.default.attributesOfItem(atPath: path))?[.size] as? Int64
    }

    /// @witness ArchiveWindowModelTests.testOpeningListsTheArchive
    /// @witness ArchiveWindowModelTests.testANestedArchiveSaysWhereItCameFrom
    func open(_ path: String, from origin: Origin? = nil) {
        archivePath = path
        self.origin = origin
        password = nil
        passwordAccepted = false
        folderPath = ""
        back = []
        forward = []
        expanded = []
    }

    /// @witness ArchiveWindowModelTests.testAnArchiveThatDoesNotOpen
    func reload() -> Bool {
        guard let path = archivePath else { return false }
        guard let info = list(path, &password) else {
            if self.info == nil { archivePath = nil }
            return false
        }
        self.info = info
        passwordAccepted = info.headersEncrypted && password != nil
        root = Node.buildTree(info.entries)
        folders = root.folders
        root.sortRecursively(key: sortKey, ascending: sortAscending)
        applyFilter()
        return true
    }

    /// @witness ArchiveWindowModelTests.testThePasswordCountsAsAcceptedOnceItHasWorked
    func keep(_ password: String?, accepted: Bool) {
        guard let password else { return }
        if let kept = self.password, kept.unicodeScalars.elementsEqual(password.unicodeScalars) {
            passwordAccepted = passwordAccepted || accepted
        } else {
            self.password = password
            passwordAccepted = accepted
        }
    }

    /// @witness ArchiveWindowModelTests.testClosingLetsGoOfTheArchive
    func close() {
        archivePath = nil
        origin = nil
        info = nil
        password = nil
        passwordAccepted = false
        root = Node(name: "", path: "", isDir: true)
        folders = [:]
        filterText = ""
        filtered = nil
        selection = []
        expanded = []
        folderPath = ""
        back = []
        forward = []
    }

    // MARK: Folders

    /// @witness ArchiveWindowModelTests.testGoingIntoFoldersAndBack
    var folder: Node { node(at: folderPath) ?? root }

    /// @witness ArchiveWindowModelTests.testGoingIntoFoldersAndBack
    /// @witness ArchiveWindowModelTests.testFoldersWhoseNamesReadAlikeStayApart
    func node(at path: String) -> Node? {
        folders[Array(path.utf8)]
    }

    /// @witness ArchiveWindowModelTests.testGoingIntoFoldersAndBack
    func enter(_ node: Node) {
        guard node.isDir, !node.path.utf8.elementsEqual(folder.path.utf8) else { return }
        back.append(folder.path)
        forward = []
        folderPath = node.path
    }

    /// @witness ArchiveWindowModelTests.testGoingIntoFoldersAndBack
    func goBack() {
        guard let path = back.popLast() else { return }
        forward.append(folder.path)
        folderPath = path
    }

    /// @witness ArchiveWindowModelTests.testGoingIntoFoldersAndBack
    func goForward() {
        guard let path = forward.popLast() else { return }
        back.append(folder.path)
        folderPath = path
    }

    /// @witness ArchiveWindowModelTests.testGoingIntoFoldersAndBack
    func goUp() {
        guard let parent = folder.parent else { return }
        enter(parent)
    }

    /// @witness ArchiveWindowModelTests.testThePathFollowsTheFolderAndTheSelection
    var pathNodes: [Node] {
        var nodes: [Node] = []
        var node: Node? = selection.count == 1 ? selection[0] : folder
        while let current = node {
            nodes.insert(current, at: 0)
            node = current.parent
        }
        return nodes
    }

    /// @witness ArchiveWindowModelTests.testASearchEndsWithTheSelectionItBeganWith
    /// @witness ArchiveWindowBrowsingTests.testASearchEndsWhereItBegan
    func search(_ text: String) -> [String] {
        if filterText.isEmpty, !text.isEmpty { selectionBeforeSearch = selection.map(\.path) }
        let ended = !filterText.isEmpty && text.isEmpty
        filterText = text
        applyFilter()
        return ended ? selectionBeforeSearch : selection.map(\.path)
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

    /// @witness ArchiveWindowModelTests.testTurkishLettersMatchEitherWay
    /// @witness ArchiveWindowBrowsingTests.testTheFilterKnowsTurkishCasePairs
    static func matches(_ path: String, _ text: String) -> Bool {
        path.range(of: text, options: .caseInsensitive) != nil
            || path.range(of: text, options: .caseInsensitive, locale: turkish) != nil
    }

    private static let turkish = Locale(identifier: "tr")

    // MARK: Texts

    var title: String? { archivePath.map { ($0 as NSString).lastPathComponent } }

    /// @witness ArchiveWindowModelTests.testANestedArchiveSaysWhereItCameFrom
    var subtitle: String? {
        if let origin { return origin.trail.joined(separator: " › ") }
        return archivePath.map { (($0 as NSString).deletingLastPathComponent as NSString).lastPathComponent }
    }

    /// @witness ArchiveWindowModelTests.testANestedArchiveSaysWhereItCameFrom
    var location: String? {
        if let origin { return ([AppInfo.abbreviate(origin.outer)] + origin.trail.dropFirst()).joined(separator: " › ") }
        return archivePath.map { AppInfo.abbreviate(($0 as NSString).deletingLastPathComponent) }
    }

    // MARK: Nesting

    struct Origin: Hashable {
        let outer: String
        let inner: [String]

        var trail: [String] {
            let through = inner.dropLast().flatMap { $0.split(separator: "/").map(String.init) }
            let folders = inner.last.map { $0.split(separator: "/").dropLast().map(String.init) } ?? []
            return [(outer as NSString).lastPathComponent] + through + folders
        }
    }

    /// @witness ArchiveWindowModelTests.testANestedArchiveSaysWhereItCameFrom
    func origin(of node: Node) -> Origin? {
        archivePath.map { Origin(outer: origin?.outer ?? $0, inner: (origin?.inner ?? []) + [node.path]) }
    }

    /// @witness ArchiveWindowModelTests.testANestedArchiveSaysWhereItCameFrom
    var extractionFolder: String? { (origin?.outer ?? archivePath).map { ($0 as NSString).deletingLastPathComponent } }

    /// @witness ArchiveWindowModelTests.testANestedArchiveSaysWhereItCameFrom
    var revealedPath: String? { origin?.outer ?? archivePath }

    /// @witness ArchiveWindowModelTests.testTheStatusLine
    /// @witness ArchiveWindowBrowsingTests.testTheStatusLineFollowsTheArchiveTheFilterAndTheSelection
    /// @witness ArchiveWindowBrowsingTests.testASelectionCountsEachItemsSizeOnce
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

    /// @witness ArchiveWindowModelTests.testTheStatusLineNamesTheFlags
    /// @witness ArchiveWindowBrowsingTests.testTheStatusLineNamesTheArchivesFlagsInTheAppsLanguage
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

    /// @witness ArchiveWindowModelTests.testTheCommandsAllowed
    /// @witness ArchiveWindowCommandTests.testEachStateEnablesTheCommandsItAllows
    func canPerform(_ command: Command) -> Bool {
        switch command {
        case .openArchive, .newArchive, .find:
            return true
        case .extractHere, .extractToFolder, .extractTo, .testArchive, .showPreview:
            return info != nil
        case .extractSelectedHere, .extractSelectedTo, .openSelected:
            return info != nil && !selection.isEmpty
        case .quickLook:
            return info != nil && selection.contains { !$0.isDir }
        case .expandAll, .collapseAll, .refresh, .revealArchive, .closeArchive:
            return info != nil
        case .goBack:
            return info != nil && !back.isEmpty
        case .goForward:
            return info != nil && !forward.isEmpty
        case .enclosingFolder:
            return info != nil && folder.parent != nil
        case .showAbout, .checkForUpdates, .showSettings, .showAssociations, .installQuickActions, .openHelp, .openReleaseNotes:
            return false
        }
    }

    // MARK: Selection

    /// @witness ArchiveWindowModelTests.testTheOutermostOfASelection
    static func outermost(_ nodes: [Node]) -> [Node] {
        let dirs = Set(nodes.filter(\.isDir).map(ObjectIdentifier.init))
        return nodes.filter { node in
            var above = node.parent
            while let folder = above {
                if dirs.contains(ObjectIdentifier(folder)) { return false }
                above = folder.parent
            }
            return true
        }
    }

    static func paths(for nodes: [Node]) -> [String] { outermost(nodes).map { $0.path } }

    /// @witness ArchiveTreeTests.testAnExtractedItemIsWhereSevenZipWritesIt
    nonisolated static func extracted(_ node: Node, in folder: String) -> String {
        let parts = node.path.split(separator: "/").map(String.init).filter { $0 != "." && $0 != ".." }
        return (folder as NSString).appendingPathComponent(parts.joined(separator: "/"))
    }
}
