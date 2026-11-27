import AppKit

extension Ops {
    /// @witness CompressOperationTests
    /// @witness LiteralNameTests.testRarIsNeverGivenAPathWithAWildcardToArchive
    /// @witness PasswordTests.testPasswordsAFormatCannotTakeAreExplained
    static func compress(items: [String], options: CompressOptions, host: NSWindow?, completion: @escaping (Bool, String) -> Void) {
        var options = options
        options.archivePath = options.writtenPath
        if options.format.isRar, let part = rarPattern(in: items) {
            Dialogs.error(loc.t("compress_failed_title"), loc.t("rar_wildcard_compress", part))
            completion(false, options.archivePath); return
        }
        if options.format.isRar, !RarTools.ensureAvailable() { completion(false, options.archivePath); return }
        if let problem = passwordProblem(options.password, format: options.format) {
            Dialogs.error(loc.t("compress_failed_title"), problem)
            completion(false, options.archivePath); return
        }
        if !options.format.isRar, options.format.supportsVolumes, options.volumeBytes == nil {
            Dialogs.error(loc.t("compress_failed_title"), loc.t("compress_invalid_volume_size", options.volumeSize ?? ""))
            completion(false, options.archivePath); return
        }
        guard let path = pathToWrite(options) else { completion(false, options.archivePath); return }
        options.archivePath = path
        let steps = options.buildSteps(items: items)
        runSteps(steps, index: 0, archive: options.archivePath, host: host) { ok, path, warnings in
            if ok, options.deleteAfter {
                moveSourcesToTrash(items, archive: path, password: options.password, warnings: warnings)
            } else if ok, !warnings.isEmpty {
                Dialogs.info(loc.t("compress_warnings_title"), warnings.joined(separator: "\n"))
            }
            completion(ok, path)
        }
    }

    /// @witness CompressOperationTests.testMovingSourcesToTheTrashTakesTheChosenItemsAlone
    /// @witness CompressOperationTests.testTheSourcesStayWhenAFileCouldNotBeRead
    /// @witness CompressOperationTests.testTheSourcesStayWhenTheArchiveIsInsideThem
    /// @witness CompressOperationTests.testASourceThatCannotBeTrashedIsReportedAsSuch
    /// @witness LiteralNameTests.testDeletingAfterArchivingDeletesTheChosenFileAlone
    private static func moveSourcesToTrash(_ items: [String], archive: String, password: String?, warnings: [String]) {
        let kept = loc.t("compress_sources_kept_title")
        if !warnings.isEmpty {
            Dialogs.error(kept, loc.t("compress_sources_kept_warnings", warnings.joined(separator: "\n")))
            return
        }
        if let holder = folder(holding: archive, among: items) {
            Dialogs.error(kept, loc.t("compress_sources_kept_inside", name(holder)))
            return
        }
        guard case .ok = ArchiveReader.list(archive, password: password.flatMap { $0.isEmpty ? nil : $0 }) else {
            Dialogs.error(kept, loc.t("compress_sources_kept"))
            return
        }
        let failed = items.filter { item in (try? moveToTrash(URL(fileURLWithPath: item))) == nil }
        if !failed.isEmpty {
            let names = failed.map { name($0) }.joined(separator: ", ")
            Dialogs.error(loc.t("compress_trash_failed_title"), loc.t("compress_trash_failed", names))
        }
    }

    static let testTrash = (NSTemporaryDirectory() as NSString).appendingPathComponent("Phantom-ArchiverTests-Trash-\(getpid())")

    static func moveToTrash(_ item: URL) throws {
        guard UnseenWindows.isOn else { try FileManager.default.trashItem(at: item, resultingItemURL: nil); return }
        try FileManager.default.createDirectory(atPath: testTrash, withIntermediateDirectories: true)
        let target = uniquePath((testTrash as NSString).appendingPathComponent(item.lastPathComponent))
        try FileManager.default.moveItem(at: item, to: URL(fileURLWithPath: target))
    }

    /// @witness CompressOperationTests.testATakenNameOffersANewNameOrCancel
    /// @witness CompressOperationTests.testSplittingOverAnEarlierSetMakesANewOne
    /// @witness RARTests.testSplittingOverAnEarlierRarSetMakesANewOne
    private static func pathToWrite(_ options: CompressOptions) -> String? {
        let path = options.archivePath
        let existingSet = options.isSplit ? firstVolume(of: path) : path
        let setExists = existingSet != path
        guard FileManager.default.fileExists(atPath: path) || setExists else { return path }
        var question = Question(topic: .question, title: loc.t("compress_exists_title", name(existingSet)))
        question.message = loc.t(setExists ? "compress_exists_split_message" : "compress_exists_message")
        question.buttons = [loc.t("compress_create_new"), loc.t("cancel")]
        return Dialogs.ask(question).button == 0 ? uniquePath(path, taken: isTaken) : nil
    }

    /// @witness CompressOperationTests.testSplitArchivesReportTheirFirstVolume
    /// @witness CompressOperationTests.testRarVolumeNames
    /// @witness RARTests.testCompressReportsTheFirstRarVolume
    /// @witness RARTests.testCompressReportsTheSfxItWrote
    static func firstVolume(of archive: String) -> String {
        let fm = FileManager.default
        guard !fm.fileExists(atPath: archive) else { return archive }
        let ns = archive as NSString
        let rarVolumes = (0..<4).map { "\(ns.deletingPathExtension).part\(String(repeating: "0", count: $0))1.\(ns.pathExtension)" }
        return ([archive + ".001"] + rarVolumes).first { fm.fileExists(atPath: $0) } ?? archive
    }

    static func isTaken(_ path: String) -> Bool { firstVolume(of: path) != path || FileManager.default.fileExists(atPath: path) }

    /// @witness CompressOperationTests.testCompressedTarsPackATarNamedAfterThem
    /// @witness LargeFileTests.testTarGzNamesItsTarAfterTheArchive
    private static func runSteps(_ steps: [CompressOptions.Step], index: Int, archive: String, host: NSWindow?,
                                 completion: @escaping (Bool, String, [String]) -> Void) {
        let cwd = (archive as NSString).deletingLastPathComponent
        guard index < steps.count else { completion(true, firstVolume(of: archive), []); return }
        let step = steps[index]
        let suffix = steps.count > 1 ? " (\(index + 1)/\(steps.count))" : ""
        let progress = OperationProgress(action: step.action, archive: archive, step: suffix)
        let next: (OperationResult) -> Void = { result in
            step.cleanup?()
            if result.cancelled {
                steps[(index + 1)...].forEach { $0.cleanup?() }
                completion(false, archive, []); return
            }
            if !result.ok {
                steps[(index + 1)...].forEach { $0.cleanup?() }
                Dialogs.error(loc.t("compress_failed_title"), result.errorSummary, details: result.output)
                completion(false, archive, [])
                return
            }
            let warning = result.code == 0 ? nil : result.errorSummary
            runSteps(steps, index: index + 1, archive: archive, host: host) { ok, path, warnings in
                completion(ok, path, (warning.map { [$0] } ?? []) + warnings)
            }
        }
        switch step.work {
        case .rar(let args, let password): runRar(progress, args: args, password: password, cwd: cwd, host: host, completion: next)
        case .sevenZip(let operation): runJob(progress, operation: operation, host: host, completion: next)
        }
    }
}
