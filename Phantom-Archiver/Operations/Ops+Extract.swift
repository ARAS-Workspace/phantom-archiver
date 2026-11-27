import AppKit

extension Ops {
    static func needsPassword(info: ArchiveInfo, names: [String]?) -> Bool {
        info.headersEncrypted || entries(of: info, in: names).contains { $0.encrypted }
    }

    static func entries(of info: ArchiveInfo, in names: [String]?) -> [ArchiveEntry] {
        guard let names else { return info.entries }
        return info.entries.filter { entry in
            names.contains { selected in entry.name == selected || entry.name.hasPrefix(selected + "/") }
        }
    }

    struct Extraction {
        let info: ArchiveInfo
        let names: [String]?
        let dest: String
        fileprivate(set) var overwrite: SevenZipBridge.Overwrite = .overwrite
        fileprivate(set) var password: String?
        fileprivate(set) var accepted = false

        init(info: ArchiveInfo, names: [String]?, dest: String) {
            self.info = info
            self.names = names
            self.dest = dest
        }

        fileprivate func with(password: String?, accepted: Bool) -> Extraction {
            var extraction = self
            extraction.password = password
            extraction.accepted = accepted
            return extraction
        }
    }

    /// @witness ExtractOperationTests
    /// @witness HostileArchiveTests
    /// @witness LiteralNameTests.testExtractingANameWithAWildcardExtractsItAlone
    /// @witness LiteralNameTests.testADestinationWithAStarIsTheFolderWrittenInto
    /// @witness DamagedArchiveTests
    static func extract(_ extraction: Extraction, password: String?, accepted: Bool = false, host: NSWindow?, quiet: Bool = false,
                        completion: @escaping (Bool, String?) -> Void) {
        let info = extraction.info
        var pw = password
        let alreadyAccepted = accepted && password != nil
        let encrypted = needsPassword(info: info, names: extraction.names)
        if encrypted, pw == nil {
            guard let entered = Dialogs.askPassword(archiveName: name(info.path)) else { completion(false, nil); return }
            pw = entered
        }
        let write = { (password: String?, accepted: Bool) in
            extract(checked: extraction.with(password: password, accepted: accepted), host: host, quiet: quiet, completion: completion)
        }
        guard let typed = pw, encrypted, !info.headersEncrypted, !alreadyAccepted else { write(pw, alreadyAccepted); return }
        findPassword(typed, of: info, names: extraction.names, host: host) { found in
            guard let found else { completion(false, pw); return }
            write(found, true)
        }
    }

    private static func extract(checked extraction: Extraction, host: NSWindow?, quiet: Bool,
                                completion: @escaping (Bool, String?) -> Void) {
        var extraction = extraction
        let tops = topLevelNames(info: extraction.info, names: extraction.names)
        let existing = tops.filter { FileManager.default.fileExists(atPath: (extraction.dest as NSString).appendingPathComponent($0)) }
        if !existing.isEmpty {
            switch Dialogs.askOverwrite(existing: existing, dest: extraction.dest) {
            case .overwrite: extraction.overwrite = .overwrite
            case .rename: extraction.overwrite = .rename
            case .skip: extraction.overwrite = .skip
            case .cancel: completion(false, extraction.password); return
            }
        }
        runExtract(extraction, host: host, quiet: quiet, completion: completion)
    }

    private static func runExtract(_ extraction: Extraction, host: NSWindow?, quiet: Bool, completion: @escaping (Bool, String?) -> Void) {
        let info = extraction.info
        let password = extraction.password
        let operation = SevenZipBridge.Operation.extract(archive: info.path, destination: extraction.dest, items: extraction.names,
                                                         overwrite: extraction.overwrite, password: password)
        func finish(_ result: OperationResult) {
            if result.cancelled { completion(false, password); return }
            if result.wrongPassword, !extraction.accepted {
                switch retry(after: password, archive: info.path) {
                case .again(let pw):
                    return runExtract(extraction.with(password: pw, accepted: false), host: host, quiet: quiet, completion: completion)
                case .cancelled: return completion(false, password)
                case .damaged: break
                }
            }
            if !result.ok {
                Dialogs.error(loc.t("extract_failed_title"), result.errorSummary, details: result.output)
                completion(false, password)
                return
            }
            if result.code == 1, !quiet {
                Dialogs.info(loc.t("extract_warnings_title"), result.errorSummary)
            }
            completion(true, password)
        }
        runJob(OperationProgress(action: "progress_extracting", archive: info.path), operation: operation, host: host, completion: finish)
    }
}
