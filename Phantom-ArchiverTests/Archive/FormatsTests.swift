import XCTest
@testable import PhantomArchiver

final class FormatsTests: XCTestCase {
    func testArchiveKinds() {
        XCTAssertEqual(Formats.kind(of: "/a/b.rar"), .rar)
        XCTAssertEqual(Formats.kind(of: "/a/b.r01"), .rar)
        XCTAssertEqual(Formats.kind(of: "/a/b.7z"), .other)
        XCTAssertTrue(Formats.isArchive("/a/b.R07"))
        XCTAssertFalse(Formats.isArchive("/a/b.txt"))
    }

    func testFolderNamedAfterArchive() {
        XCTAssertEqual(Ops.folderNamedAfterArchive("/a/photos.zip"), "/a/photos")
        XCTAssertEqual(Ops.folderNamedAfterArchive("/a/photos.part1.rar"), "/a/photos")
        XCTAssertEqual(Ops.folderNamedAfterArchive("/a/photos.7z.001"), "/a/photos")
        XCTAssertEqual(Ops.folderNamedAfterArchive("/a/photos.tar.gz"), "/a/photos")
    }
}
