import XCTest
@testable import PhantomArchiver

/// Going into folders and back: a folder entered, or reached again with Forward, opens at its top.
extension ArchiveWindowBrowsingTests {
    /// A folder entered, or reached again with Forward, opens at its top, whatever the folder left was scrolled to; Back
    /// comes out with the folder left selected in view. The new folder kept the old one's scroll offset, its first rows
    /// out of view.
    func testAFolderEnteredOpensAtItsTop() throws {
        for index in 0..<60 { try write(Data(count: 10), "long/file\(index).txt", year: 2020) }
        for index in 0..<60 { try write(Data(count: 10), "long/zz-folder/inner\(index).txt", year: 2020) }
        let archive = workspace.path("long.zip")
        create(archive, [workspace.path("long/zz-folder")] + (0..<60).map { workspace.path("long/file\($0).txt") },
               SevenZipBridge.CreateOptions(format: "zip"))
        let controller = try opened(archive)
        controller.show()
        defer { controller.close() }
        let outline = controller.list.outline
        let window = try XCTUnwrap(controller.window)
        window.setContentSize(NSSize(width: 700, height: 300))
        window.layoutIfNeeded()
        let firstRowShows = { outline.visibleRect.minY <= outline.rect(ofRow: 0).minY + 1 }

        let folder = try XCTUnwrap(controller.model.node(at: "zz-folder"))
        outline.selectRowIndexes([outline.row(forItem: folder)], byExtendingSelection: false)
        outline.scrollRowToVisible(outline.numberOfRows - 1)
        XCTAssertFalse(firstRowShows(), "the list did not scroll")
        controller.perform(.openSelected)
        XCTAssertEqual((outline.child(0, ofItem: nil) as? Node)?.path, "zz-folder/inner0.txt")
        XCTAssertTrue(firstRowShows(), "the folder entered did not open at its top")

        controller.perform(.goBack)
        XCTAssertEqual(controller.model.selection.map(\.path), ["zz-folder"])
        outline.scrollRowToVisible(outline.numberOfRows - 1)
        controller.perform(.goForward)
        XCTAssertTrue(firstRowShows(), "the folder reached with Forward did not open at its top")
    }
}
