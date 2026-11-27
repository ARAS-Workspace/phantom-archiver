import XCTest
@testable import PhantomArchiver

/// Every language pack in the bundle, translations/<code>.json, says which language it is and stays in step with
/// English, the pack the others are read against, which has every key the sources ask for.
final class LocalizationTests: XCTestCase {
    private func specifiers(_ text: String) throws -> [String] {
        let specifier = try NSRegularExpression(pattern: #"%(?:\d+\$)?[-+ #0]*\d*(?:\.\d+)?(?:ll|l|h)?[@dDuUxXoOfeEgGcCsSp%]"#)
        let range = NSRange(text.startIndex..., in: text)
        return specifier.matches(in: text, range: range).map { (text as NSString).substring(with: $0.range) }.sorted()
    }

    /// Each pack's metadata names its own file's code, the language's name as Settings shows it, and the README Help
    /// opens for it, if it has one of its own; no two packs share a name.
    func testEveryPackSaysWhichLanguageItIs() throws {
        let codes = try Translations.codes()
        XCTAssertTrue(Set(codes).isSuperset(of: ["en", "tr"]), "\(codes)")
        var names: [String] = []
        for code in codes {
            let metadata = try Translations.metadata(code)
            XCTAssertEqual(metadata.code, code, "\(code).json names another language")
            XCTAssertEqual(metadata.name, metadata.name.trimmingCharacters(in: .whitespacesAndNewlines), code)
            XCTAssertFalse(metadata.name.isEmpty, "\(code).json has no name")
            if let readme = metadata.readme { XCTAssertTrue(readme.hasSuffix(".md") && !readme.contains("/"), "\(code): \(readme)") }
            names.append(metadata.name)
        }
        XCTAssertEqual(Set(names).count, names.count, "\(names)")
        XCTAssertEqual(try Translations.metadata("en"), Translations.Metadata(code: "en", name: "English", readme: "README.md"))
        XCTAssertEqual(try Translations.metadata("tr"), Translations.Metadata(code: "tr", name: "Türkçe", readme: "README_TR.md"))
    }

    func testEveryPackHasTheKeysOfEnglish() throws {
        let english = try Translations.texts("en")
        for code in try Translations.codes() where code != "en" {
            let texts = try Translations.texts(code)
            XCTAssertEqual(Set(english.keys).subtracting(texts.keys), [], "missing in \(code).json")
            XCTAssertEqual(Set(texts.keys).subtracting(english.keys), [], "in \(code).json but not in en.json")
        }
    }

    func testFormatSpecifiersMatch() throws {
        let english = try Translations.texts("en")
        for code in try Translations.codes() where code != "en" {
            let texts = try Translations.texts(code)
            for (key, text) in english {
                XCTAssertEqual(try specifiers(text), try specifiers(texts[key] ?? ""), "\(code): \(key)")
            }
        }
    }

    func testEveryKeyInTheSourcesExists() throws {
        let english = try Translations.texts("en")
        let files = try XCTUnwrap(FileManager.default.enumerator(at: Repository.sources, includingPropertiesForKeys: nil))
        let call = try NSRegularExpression(pattern: #"loc\.t\("([a-z0-9_]+)""#)
        var used = Set<String>()
        for case let url as URL in files where url.pathExtension == "swift" {
            let text = try String(contentsOf: url, encoding: .utf8)
            for match in call.matches(in: text, range: NSRange(text.startIndex..., in: text)) {
                used.insert((text as NSString).substring(with: match.range(at: 1)))
            }
        }
        XCTAssertFalse(used.isEmpty)
        XCTAssertEqual(used.subtracting(english.keys), [], "keys used in the sources but missing from en.json")
    }

    /// The Turkish texts call the Trash what macOS calls it, Çöp Sepeti, as Finder and the Dock do.
    func testTheTurkishTextsCallTheTrashAsMacOSDoes() throws {
        let url = Repository.root.appendingPathComponent("Phantom-Archiver/Localization/translations/tr.json")
        let pack = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
        let texts = try XCTUnwrap(pack["data"] as? [String: String])
        let trash = texts.filter { $0.value.contains("Çöp") }
        XCTAssertFalse(trash.isEmpty)
        for (key, text) in trash { XCTAssertTrue(text.contains("Çöp Sepeti"), "\(key): \(text)") }
    }
}
