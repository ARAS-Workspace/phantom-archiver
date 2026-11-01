import AppKit

extension Ops {
    /// @witness CommandLineModeTests.testTestReportsTheResult
    /// @witness RARTests.testRar5IsListedExtractedAndTested
    /// @witness DamagedArchiveTests
    /// @witness ExtractOperationTests.testAWarningIsToldByTestAsByExtract
    static func test(info: ArchiveInfo, password: String?, accepted: Bool = false, host: NSWindow?,
                     completion: @escaping (Bool, String?) -> Void) {
        var pw = password
        if info.hasEncryptedFiles, pw == nil {
            guard let entered = Dialogs.askPassword(archiveName: name(info.path)) else { completion(false, nil); return }
            pw = entered
        }
        runTest(info: info, password: pw, accepted: accepted && password != nil, host: host, completion: completion)
    }

    private static func runTest(info: ArchiveInfo, password: String?, accepted: Bool, host: NSWindow?,
                                completion: @escaping (Bool, String?) -> Void) {
        let operation = SevenZipBridge.Operation.test(archive: info.path, password: password)
        runJob(OperationProgress(action: "progress_testing", archive: info.path), operation: operation, host: host) { result in
            if result.cancelled { completion(false, password); return }
            if result.wrongPassword, !accepted {
                switch retry(after: password, archive: info.path) {
                case .again(let pw): return runTest(info: info, password: pw, accepted: false, host: host, completion: completion)
                case .cancelled: return completion(false, password)
                case .damaged: break
                }
            }
            if result.code == 1 {
                Dialogs.info(loc.t("test_warnings_title"), result.errorSummary)
            } else if result.ok {
                Dialogs.info(loc.t("test_passed_title"), loc.t("test_passed_message", name(info.path)))
            } else {
                Dialogs.error(loc.t("test_failed_title"), result.errorSummary, details: result.output)
            }
            completion(result.ok, password)
        }
    }
}
