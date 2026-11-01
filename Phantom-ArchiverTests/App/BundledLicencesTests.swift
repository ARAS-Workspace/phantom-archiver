import XCTest

/// The licences every copy of the app carries in its resources, which About → Licences shows: the MIT notice of the
/// app's own code, the third-party notices, 7-Zip's licence and the GNU LGPL 2.1 it refers to.
final class BundledLicencesTests: XCTestCase {
    /// Each resource and the repository file it is copied from.
    private let licences = [
        "LICENSE": "LICENSE",
        "THIRD_PARTY_LICENSES": "THIRD_PARTY_LICENSES",
        "7zip-license.txt": "Libraries/SevenZipKit/LICENSE",
        "lgpl-2.1.txt": "Libraries/SevenZipKit/copying.txt",
    ]

    private func bundled(_ name: String) throws -> Data {
        let resources = try XCTUnwrap(Bundle.main.resourceURL)
        return try Data(contentsOf: resources.appendingPathComponent(name))
    }

    /// The build step copies the files byte for byte, under the names About opens them by.
    func testTheAppCarriesItsLicencesByteForByte() throws {
        for (resource, source) in licences {
            let original = try Data(contentsOf: Repository.root.appendingPathComponent(source))
            XCTAssertEqual(try bundled(resource), original, "\(resource) differs from \(source)")
        }
    }

    /// MIT asks for the original copyright notice in every copy: Mesut Çevik's line stays as he wrote it, with the
    /// precomposed Ç of the original LICENSE, whatever else changes in the file.
    func testTheBundledLicenceKeepsTheOriginalCopyrightLine() throws {
        let line = Data("\nCopyright (c) 2026 Mesut \u{C7}evik (github.com/mstcvk)\n".utf8)
        XCTAssertNotNil(try bundled("LICENSE").range(of: line))
    }

    /// The text 7-Zip's licence refers to is the LGPL itself, version 2.1, and not another text under its name.
    func testTheLgplTextIsVersion2Point1() throws {
        let head = try XCTUnwrap(String(bytes: try bundled("lgpl-2.1.txt").prefix(200), encoding: .ascii))
        XCTAssertTrue(head.contains("GNU LESSER GENERAL PUBLIC LICENSE"), head)
        XCTAssertTrue(head.contains("Version 2.1, February 1999"), head)
    }

    /// The vendored 7-Zip's release and repository, as SOURCE records them: "mac-v26.05+PhantomArchiver.Patch.2" and
    /// "https://github.com/ARAS-Workspace/7zip-lib".
    static func sevenZipRelease() throws -> (tag: String, repository: String) {
        let source = try String(contentsOf: Repository.root.appendingPathComponent("Libraries/SevenZipKit/SOURCE"), encoding: .utf8)
        let release = try XCTUnwrap(source.split(separator: "\n").first { $0.hasPrefix("Release:") })
        let url = try XCTUnwrap(release.split(separator: " ").last.map(String.init))
        let parts = url.components(separatedBy: "/releases/tag/")
        XCTAssertEqual(parts.count, 2, url)
        return (try XCTUnwrap(parts.last?.removingPercentEncoding), try XCTUnwrap(parts.first))
    }

    /// The third-party notices describe the 7-Zip the app links statically, as section 6 of the LGPL asks: the release
    /// SOURCE names and its repository, the files of 7-Zip the fork changes, and the two licence texts the app carries.
    func testTheThirdPartyNoticesDescribeThe7ZipItLinks() throws {
        let notices = try XCTUnwrap(String(data: try bundled("THIRD_PARTY_LICENSES"), encoding: .utf8))
        let release = try Self.sevenZipRelease()
        let version = release.tag.replacingOccurrences(of: "mac-v", with: "")
        for expected in [version, release.repository, "CPP/7zip/Archive/Zip/", "ZipItem.cpp", "StringConvert.cpp",
                         "StringConvert.h", "CPP/7zip/UI/", "ArchiveExtractCallback.cpp", "ArchiveExtractCallback.h",
                         "Extract.cpp", "Extract.h", "7zip-license.txt", "lgpl-2.1.txt", "Igor Pavlov"] {
            XCTAssertTrue(notices.contains(expected), expected)
        }
    }

}
