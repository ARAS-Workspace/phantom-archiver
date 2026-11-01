import XCTest
@testable import PhantomArchiver

/// A free name beside a taken one: the number goes before the extension, before both of a compressed tar's whatever
/// their case, and a name that is no more than such an extension, or has none, is numbered by its last part or whole.
final class PathsTests: XCTestCase {
    func testAFreeNameKeepsTheExtensions() {
        let taken: Set<String> = ["/x/a.zip", "/x/a 2.zip", "/x/b.tar.gz", "/x/C.TAR.XZ", "/x/.tar.gz", "/x/notes", "/x/v.tar"]
        let free = { (path: String) in uniquePath(path) { taken.contains($0) } }
        XCTAssertEqual(free("/x/a.zip"), "/x/a 3.zip")
        XCTAssertEqual(free("/x/b.tar.gz"), "/x/b 2.tar.gz")
        XCTAssertEqual(free("/x/C.TAR.XZ"), "/x/C 2.TAR.XZ")
        XCTAssertEqual(free("/x/.tar.gz"), "/x/.tar 2.gz")
        XCTAssertEqual(free("/x/notes"), "/x/notes 2")
        XCTAssertEqual(free("/x/v.tar"), "/x/v 2.tar")
        XCTAssertEqual(free("/x/free.zip"), "/x/free.zip")
    }
}
