import AppKit

/// All archive operations: used both from the window and from the Finder Quick Actions.
enum Ops {

    // MARK: Shared job runners (with progress window)

    /// An operation of the 7-Zip library, which counts bytes.
    static func runJob(_ progress: OperationProgress, operation: SevenZipBridge.Operation, host: NSWindow?,
                       completion: @escaping (RarResult) -> Void) {
        // Operations start on the main thread, and the job reports there
        MainActor.assumeIsolated {
            let end = OperationCenter.begin()
            let window = ProgressWindow.present(progress, on: host)
            DockProgress.track(progress)
            let job = SevenZipBridge.Job()
            job.onItem = { progress.reached(item: $0) }
            job.onProgress = { done, total in progress.reached(done: done, of: total) }
            progress.onCancel = { job.cancel() }
            job.start(operation) { outcome in
                finish(progress, window)
                completion(RarResult(outcome))
                end()
            }
        }
    }

    /// The user's RAR tool.
    static func runRar(_ progress: OperationProgress, args: [String], password: String? = nil, cwd: String? = nil, host: NSWindow?,
                       completion: @escaping (RarResult) -> Void) {
        MainActor.assumeIsolated {
            let end = OperationCenter.begin()
            let window = ProgressWindow.present(progress, on: host)
            DockProgress.track(progress)
            let job = RarJob()
            job.onEvent = { event in
                switch event {
                case .file(let name): progress.reached(item: name)
                // rar's percentage is the overall progress of the archive
                case .progress(let percent): progress.reached(percent: percent)
                }
            }
            progress.onCancel = { job.cancel() }
            job.start(args, cwd: cwd, password: password) { result in
                finish(progress, window)
                completion(result)
                end()
            }
        }
    }

    /// Takes the window down, or keeps it from coming up, takes the operation off the Dock, and lets go of what Cancel
    /// would stop: the job holds the progress while it runs, so holding the job back kept both, with the name of every
    /// item, once the operation had ended.
    @MainActor
    private static func finish(_ progress: OperationProgress, _ window: HostWindow) {
        window.dismiss()
        DockProgress.untrack(progress)
        progress.onCancel = nil
    }

    static func name(_ path: String) -> String { (path as NSString).lastPathComponent }

    // MARK: Listing (with password loop)

    /// Lists the archive; asks for a password if needed. Returns nil on cancel.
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

    static func folderNamedAfterArchive(_ archive: String) -> String {
        let ns = archive as NSString
        var base = (ns.deletingPathExtension as NSString).lastPathComponent
        // multi-volume archives: "name.part1" → "name", "name.7z.001" → "name"
        if let range = base.range(of: #"\.part\d+$"#, options: [.regularExpression, .caseInsensitive]) { base.removeSubrange(range) }
        if ns.pathExtension.range(of: #"^\d{3}$"#, options: .regularExpression) != nil {
            base = (base as NSString).deletingPathExtension
        }
        // name.tar.gz → name
        if base.lowercased().hasSuffix(".tar") { base = String(base.dropLast(4)) }
        return (ns.deletingLastPathComponent as NSString).appendingPathComponent(base)
    }

    /// rar reads every name and path it is given as a pattern, a list's names too, and has no switch to stop it: the
    /// first part of `items` holding "*", "?" or a line break, which rar is never given; nil when there is none.
    static func rarPattern(in items: [String]) -> String? {
        for item in items {
            // By Unicode scalars: Swift's characters join "\r\n" into one, and a mark onto the "*" or "?" before it
            let part = item.split(separator: "/").first { $0.unicodeScalars.contains { "*?\n\r".unicodeScalars.contains($0) } }
            if let part { return String(part) }
        }
        return nil
    }

    /// Top-level names to extract (names nil → whole archive)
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

    /// After extraction: selects the extracted top-level items in Finder (or the destination folder if none)
    static func revealExtracted(info: ArchiveInfo, names: [String]?, dest: String) {
        guard Prefs.revealAfterExtract else { return }
        let urls = topLevelNames(info: info, names: names).map { URL(fileURLWithPath: (dest as NSString).appendingPathComponent($0)) }
            .filter { FileManager.default.fileExists(atPath: $0.path) }
        if urls.isEmpty { revealInFinder(dest) } else { NSWorkspace.shared.activateFileViewerSelecting(Array(urls.prefix(50))) }
    }
}
