import Foundation

/// @witness OperationResultTests
/// @witness RARTests.testWhatRarCannotAddIsToldWithoutItsBanner
struct OperationResult {
    let code: Int32
    let output: String
    var cancelled: Bool = false
    var wrongPassword: Bool = false
    var notArchive: Bool = false

    var ok: Bool { code == 0 || code == 1 }

    var errorSummary: String {
        let lines = output.components(separatedBy: "\n")
            .map { $0.replacingOccurrences(of: "\u{8}", with: "").trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
            .filter {
                !$0.hasPrefix("RAR ") && !$0.hasPrefix("Trial version") && !$0.hasPrefix("Evaluation copy")
            }
        let interesting = lines.filter { line in
            line.contains("error") || line.contains("Error") || line.contains("ERROR") || line.contains("Incorrect")
                || line.contains("Wrong")
                || line.contains("failed") || line.contains("Failed") || line.contains("not RAR") || line.contains("Cannot")
                || line.contains("Can not")
                || line.contains("No files") || line.contains("Checksum") || line.contains("CRC") || line.contains("denied")
                || line.contains("Total errors")
                || line.contains("Unexpected end") || line.contains("Data Error") || line.contains("Unsupported")
        }
        let chosen = interesting.isEmpty ? Array(lines.suffix(6)) : Array(interesting.suffix(8))
        return chosen.joined(separator: "\n")
    }
}
