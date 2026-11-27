import Foundation
import XCTest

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
