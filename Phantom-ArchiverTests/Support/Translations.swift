import Foundation
import XCTest
@testable import PhantomArchiver

/// The language packs the app bundle carries, read on their own, apart from LocalizationManager: each is
/// translations/<code>.json, the language's metadata beside its texts under data.
enum Translations {
    struct Metadata: Decodable, Equatable {
        let code: String
        let name: String
        let readme: String?
    }

    private struct Pack: Decodable {
        let metadata: Metadata
        let data: [String: String]
    }

    /// The codes of the packs in the bundle, from their file names, in order.
    static func codes() throws -> [String] {
        let folder = try XCTUnwrap(Bundle.main.resourceURL).appendingPathComponent("translations")
        return try FileManager.default.contentsOfDirectory(atPath: folder.path)
            .filter { $0.hasSuffix(".json") }
            .map { String($0.dropLast(".json".count)) }
            .sorted()
    }

    static func metadata(_ code: String) throws -> Metadata {
        try pack(code).metadata
    }

    static func texts(_ code: String) throws -> [String: String] {
        try pack(code).data
    }

    static func text(_ key: String, in code: String) throws -> String {
        try XCTUnwrap(texts(code)[key], "\(key) is not in \(code).json")
    }

    private static func pack(_ code: String) throws -> Pack {
        let url = try XCTUnwrap(Bundle.main.url(forResource: code, withExtension: "json", subdirectory: "translations"),
                                "\(code).json is not in the app bundle")
        return try JSONDecoder().decode(Pack.self, from: Data(contentsOf: url))
    }
}

extension Translations {
    /// A folder of language packs, the bundle's and a third written from English, Indonesian by name and without a
    /// README of its own, whose name comes first and code between theirs: each of its texts is English's in ⟨ ⟩, and it
    /// lacks `missing`.
    static func folderWithAThirdLanguage(in workspace: Workspace, missing: String) throws -> URL {
        let folder = workspace.url("translations")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        for code in try codes() {
            let source = try XCTUnwrap(Bundle.main.url(forResource: code, withExtension: "json", subdirectory: "translations"))
            try FileManager.default.copyItem(at: source, to: folder.appendingPathComponent("\(code).json"))
        }
        var texts = try texts("en").mapValues(thirdText)
        texts[missing] = nil
        let pack: [String: Any] = ["metadata": ["code": "id", "name": "Bahasa Indonesia"], "data": texts]
        try JSONSerialization.data(withJSONObject: pack).write(to: folder.appendingPathComponent("id.json"))
        return folder
    }

    /// The third language's text for English's `text`.
    static func thirdText(_ text: String) -> String { "⟨\(text)⟩" }
}

extension LocalizationManager.Language {
    /// The bundle's English and Turkish, the languages the tests read the app in.
    static var en: Self { bundled("en") }
    static var tr: Self { bundled("tr") }

    private static func bundled(_ code: String) -> Self {
        guard let language = loc.languages.first(where: { $0.code == code }) else { preconditionFailure("no \(code).json in the bundle") }
        return language
    }
}
