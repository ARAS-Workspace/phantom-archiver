import SwiftUI
import XCTest
@testable import MacRAR

/// Every state the previews show draws in English and Turkish, light and dark, and after a live language switch draws
/// exactly as it does built in that language. Every #Preview shows a catalog entry, and every entry has its three.
/// The language managers save to one suite of the class's own.
@MainActor
final class PreviewCatalogTests: XCTestCase {
    private let suiteName = "MacRARTests-PreviewCatalogTests"
    /// Entries that draw differently after a live language switch, with the known-issue test that pins each.
    private let knownIssues = ["Licences": "LicencesTests.testTheTabsFollowALiveLanguageSwitchIsAKnownIssue"]
    private var defaults: UserDefaults!

    override func setUpWithError() throws {
        defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defaults.removePersistentDomain(forName: suiteName)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suiteName)
        defaults = nil
    }

    func testEveryEntryDrawsInBothLanguagesAndSchemesAndFollowsASwitch() throws {
        XCTAssertFalse(PreviewCatalog.entries.isEmpty)
        for entry in PreviewCatalog.entries {
            for scheme in [ColorScheme.light, .dark] {
                var drawn: [NSBitmapImageRep] = []
                for language in LocalizationManager.Language.allCases {
                    let fresh = try image(entry, scheme, LocalizationManager.preview(language, defaults: defaults))
                    drawn.append(fresh)
                    let switching = LocalizationManager.preview(language == .tr ? .en : .tr, defaults: defaults)
                    let host = Hosting.view(PreviewCatalog.view(entry, loc: switching), scheme: scheme)
                    _ = try Hosting.image(of: host, size: entry.size)
                    switching.current = language
                    let switched = try Hosting.image(of: host, size: entry.size)
                    if let issue = knownIssues[entry.id] {
                        XCTExpectFailure(issue) { assertSameImage(switched, fresh, "\(entry.id), \(language), \(scheme)") }
                    } else {
                        assertSameImage(switched, fresh, "\(entry.id), \(language), \(scheme)")
                    }
                }
                // A view that ignores the manager it is given draws one language whatever the preview asks for
                XCTAssertTrue(entry.wordless || !Hosting.same(drawn[0], drawn[1]), "\(entry.id) draws alike in both languages")
            }
        }
    }

    func testEntryNamesAreUnique() {
        let names = PreviewCatalog.entries.map(\.id)
        XCTAssertEqual(names.count, Set(names).count, "\(names)")
    }

    /// A #Preview is one line at the start of a line, showing the entry its title names in the variant its title
    /// names; any other is a stray.
    func testEveryPreviewShowsAnEntryAndEveryEntryHasItsThree() throws {
        let entries = Set(PreviewCatalog.entries.map(\.id))
        var shown: [String: Set<String>] = [:]
        var strays: [String] = []
        for (file, text) in try sources() {
            for (number, line) in text.components(separatedBy: "\n").enumerated()
            where line.trimmingCharacters(in: .whitespaces).hasPrefix("#Preview") {
                guard let (state, variant) = wrapper(in: line), entries.contains(state) else {
                    strays.append("\(file):\(number + 1): \(line)")
                    continue
                }
                shown[state, default: []].insert(variant)
            }
        }
        XCTAssertEqual(strays, [], "a #Preview that is not one line showing a catalog entry")
        for state in entries {
            XCTAssertEqual(shown[state] ?? [], ["Light", "Dark", "Turkish"], state)
        }
    }

    // MARK: Helpers

    private func image(_ entry: PreviewEntry, _ scheme: ColorScheme, _ loc: LocalizationManager) throws -> NSBitmapImageRep {
        try Hosting.image(PreviewCatalog.view(entry, loc: loc), scheme: scheme, size: entry.size)
    }

    /// `#Preview("<State> — <Variant>") { PreviewCatalog.preview("<State>", .<variant>) }`: the state and the variant,
    /// when the two names agree.
    private func wrapper(in line: String) -> (String, String)? {
        let pattern = NSRegularExpression(
            literal: #"^#Preview\("(.+) — (Light|Dark|Turkish)"\) \{ PreviewCatalog\.preview\("(.+)", \.(light|dark|turkish)\) \}$"#)
        guard let match = pattern.firstMatch(in: line, range: NSRange(line.startIndex..., in: line)) else { return nil }
        let parts = (1...4).map { (line as NSString).substring(with: match.range(at: $0)) }
        guard parts[0] == parts[2], parts[1].lowercased() == parts[3] else { return nil }
        return (parts[0], parts[1])
    }

    /// Every Swift file of the app, by its path under MacRAR/.
    private func sources() throws -> [(String, String)] {
        let files = try XCTUnwrap(FileManager.default.enumerator(at: Repository.sources, includingPropertiesForKeys: nil))
        return try files.compactMap { $0 as? URL }.filter { $0.pathExtension == "swift" }.map {
            (String($0.path.dropFirst(Repository.sources.path.count + 1)), try String(contentsOf: $0, encoding: .utf8))
        }
    }
}
