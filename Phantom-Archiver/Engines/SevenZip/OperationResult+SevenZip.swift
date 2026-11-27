import Foundation

extension OperationResult {
    /// @witness OperationResultTests.testACompressedTarPastTheFreeSpaceIsSaidInTheAppsWords
    /// @witness ArchiveReaderTests.testACompressedTarPastTheSpaceAllowedIsSaidInTheAppsWords
    static func message(for code: SevenZipBridge.Code, _ message: String) -> String {
        code == .noSpace ? loc.t("compressed_tar_no_space") : message
    }

    init(_ outcome: SevenZipBridge.Outcome) {
        var lines = outcome.messages
        let error = Self.message(for: outcome.code, outcome.error)
        if !error.isEmpty, !lines.contains(where: { $0.contains(error) }) {
            lines.append("ERROR: " + error)
        }
        let code: Int32
        switch outcome.code {
        case .ok: code = 0
        case .warning: code = 1
        default: code = 2
        }
        self.init(code: code, output: lines.joined(separator: "\n"),
                  cancelled: outcome.code == .cancelled,
                  wrongPassword: outcome.code.isPasswordProblem,
                  notArchive: outcome.code == .notArchive)
    }
}
