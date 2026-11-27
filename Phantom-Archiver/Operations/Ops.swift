import AppKit

enum Ops {
    /// @witness OperationPresenterTests.testTheAppPresentsItsOperationsWithTheProgressWindowAndTheDock
    static var presenter: (any OperationPresenter)?

    // MARK: Shared job runners (with progress window)

    /// @witness SevenZipBridgeTests.testProgressAndItemsReachTheMainQueue
    /// @witness DockProgressTests.testAnOperationIsOnTheDockWhileItRuns
    static func runJob(_ progress: OperationProgress, operation: SevenZipBridge.Operation, host: NSWindow?,
                       completion: @escaping (OperationResult) -> Void) {
        MainActor.assumeIsolated {
            let end = OperationCenter.begin(progress)
            let dismiss = presenter?.begin(progress, on: host) ?? {}
            let job = SevenZipBridge.Job()
            job.onItem = { progress.reached(item: $0) }
            job.onProgress = { done, total in progress.reached(done: done, of: total) }
            progress.onCancel = { job.cancel() }
            job.start(operation) { outcome in
                finish(progress, dismiss)
                completion(OperationResult(outcome))
                end()
            }
        }
    }

    /// @witness RARTests.testARarOperationCountsUntilItHasReported
    /// @witness LargeFileTests.testRarNamesEachFileWhileItPacksThem
    static func runRar(_ progress: OperationProgress, args: [String], password: String? = nil, cwd: String? = nil, host: NSWindow?,
                       completion: @escaping (OperationResult) -> Void) {
        MainActor.assumeIsolated {
            let end = OperationCenter.begin(progress)
            let dismiss = presenter?.begin(progress, on: host) ?? {}
            let job = RarJob()
            job.onEvent = { event in
                switch event {
                case .file(let name): progress.reached(item: name)
                case .progress(let percent): progress.reached(percent: percent)
                }
            }
            progress.onCancel = { job.cancel() }
            job.start(args, cwd: cwd, password: password) { result in
                finish(progress, dismiss)
                completion(result)
                end()
            }
        }
    }

    @MainActor
    private static func finish(_ progress: OperationProgress, _ dismiss: () -> Void) {
        dismiss()
        progress.onCancel = nil
    }

    static func name(_ path: String) -> String { (path as NSString).lastPathComponent }

    // MARK: Listing (with password loop)

    /// @witness ArchiveReaderTests.testEncryptedHeadersAskForThePassword
    /// @witness RARTests.testEncryptedHeadersHideTheListing
    static func listInteractive(archive: String, password: inout String?) -> ArchiveInfo? {
        var wrong = false
        while true {
            switch ArchiveReader.list(archive, password: password) {
            case .ok(let info):
                return info
            case .wrongPassword:
                if let decomposed = decomposedForm(of: password) {
                    password = decomposed
                    continue
                }
                guard let pw = Dialogs.askPassword(archiveName: name(archive), wrong: wrong) else { return nil }
                password = pw
                wrong = true
            case .error(let result):
                if result.notArchive {
                    Dialogs.error(loc.t("open_failed_title"), loc.t("open_failed_unsupported", name(archive)))
                } else {
                    Dialogs.error(loc.t("open_failed_title"), result.errorSummary, details: result.output)
                }
                return nil
            }
        }
    }

    // MARK: Destination folder helpers

    /// @witness FormatsTests.testFolderNamedAfterArchive
    static func folderNamedAfterArchive(_ archive: String) -> String {
        let ns = archive as NSString
        var base = (ns.deletingPathExtension as NSString).lastPathComponent
        if let range = base.range(of: #"\.part\d+$"#, options: [.regularExpression, .caseInsensitive]) { base.removeSubrange(range) }
        if ns.pathExtension.range(of: #"^\d{3}$"#, options: .regularExpression) != nil {
            base = (base as NSString).deletingPathExtension
        }
        if base.lowercased().hasSuffix(".tar") { base = String(base.dropLast(4)) }
        return (ns.deletingLastPathComponent as NSString).appendingPathComponent(base)
    }

    /// @witness LiteralNameTests.testRarIsNeverGivenALineBreakOrAWildcardThatCombines
    /// @witness LiteralNameTests.testRarIsNeverGivenAPathWithAWildcardToArchive
    static func rarPattern(in items: [String]) -> String? {
        for item in items {
            let part = item.split(separator: "/").first { $0.unicodeScalars.contains { "*?\n\r".unicodeScalars.contains($0) } }
            if let part { return String(part) }
        }
        return nil
    }

    static func topLevelNames(info: ArchiveInfo, names: [String]?) -> [String] {
        guard let names else { return info.topLevelNames }
        var seen = Set<String>()
        return names.compactMap { entryName in
            guard let top = ArchiveInfo.topName(of: entryName) else { return nil }
            return seen.insert(top).inserted ? top : nil
        }
    }

    static func revealInFinder(_ path: String) {
        NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: path)])
    }

    static func revealExtracted(info: ArchiveInfo, names: [String]?, dest: String) {
        guard Prefs.revealAfterExtract else { return }
        let urls = topLevelNames(info: info, names: names).map { URL(fileURLWithPath: (dest as NSString).appendingPathComponent($0)) }
            .filter { FileManager.default.fileExists(atPath: $0.path) }
        if urls.isEmpty { revealInFinder(dest) } else { NSWorkspace.shared.activateFileViewerSelecting(Array(urls.prefix(50))) }
    }
}
