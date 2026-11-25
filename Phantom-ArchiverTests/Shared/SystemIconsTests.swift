import XCTest
@testable import PhantomArchiver

/// A type's system icon is taken once and drawn from then on. Asked again, Icon Services can answer a type's icon with
/// its label or without it (a HEIC document's "HEIC"), and the preview catalog drew one archive window with the label
/// and the same window without it, under load.
@MainActor
final class SystemIconsTests: XCTestCase {
    func testATypesIconIsTakenOnce() {
        XCTAssertTrue(SystemIcons.icon(ofType: "heic") === SystemIcons.icon(ofType: "heic"))
        XCTAssertTrue(SystemIcons.icon(for: .folder) === SystemIcons.icon(for: .folder))
        XCTAssertFalse(SystemIcons.icon(ofType: "heic") === SystemIcons.icon(ofType: "zip"))
    }

    /// Every type icon the app draws comes through SystemIcons: no other source asks the system for one. A file's own
    /// icon (icon(forFile:)) is the file's and is asked for as it is.
    func testOnlySystemIconsAsksForATypesIcon() throws {
        let files = try XCTUnwrap(FileManager.default.enumerator(at: Repository.sources, includingPropertiesForKeys: nil))
        var found: [String] = []
        for case let url as URL in files where url.pathExtension == "swift" && url.lastPathComponent != "SystemIcons.swift" {
            let lines = try String(contentsOf: url, encoding: .utf8).components(separatedBy: "\n")
            for (index, line) in lines.enumerated() where line.contains("NSWorkspace.shared.icon(for:") {
                found.append("\(url.lastPathComponent):\(index + 1)")
            }
        }
        XCTAssertEqual(found, [], "a type icon is asked for outside SystemIcons")
    }
}
