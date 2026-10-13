import Foundation

/// The repository the tests belong to, found from this file (Phantom-ArchiverTests/Support/Repository.swift), so a test
/// finds the sources and External/ wherever in Phantom-ArchiverTests it sits.
enum Repository {
    static let root = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

    /// Phantom-Archiver/, the app's sources.
    static let sources = root.appendingPathComponent("Phantom-Archiver")

    /// External/, where the fetched rar and the generated large files are.
    static let external = root.appendingPathComponent("External")
}
