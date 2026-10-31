import XCTest
@testable import PhantomArchiver

/// The list's columns, as Finder's: the header's menu shows and hides them, the name column stays first, and a double
/// click on a divider fits the widest text.
extension ArchiveWindowBrowsingTests {
    /// The header's menu lists every column but the name, which always shows, ticked while it shows; choosing one hides
    /// or shows it, as Finder's header menu does.
    func testTheHeaderMenuShowsAndHidesTheColumns() throws {
        let controller = try opened(try browsingArchive())
        defer { controller.close() }
        let outline = controller.list.outline
        let menu = try XCTUnwrap(outline.headerView?.menu, "the header has no menu")
        let names = ["column_encrypted", "column_size", "column_packed", "column_ratio", "column_modified"]
            .map { controller.localization.t($0) }
        XCTAssertEqual(menu.items.map(\.title), names + ["CRC32"])
        menu.update()
        XCTAssertEqual(menu.items.map(\.state), Array(repeating: .on, count: 6))
        let size = try XCTUnwrap(menu.items.first {
            $0.representedObject as? NSUserInterfaceItemIdentifier == ArchiveOutlineController.sizeCol
        })
        menu.performActionForItem(at: menu.index(of: size))
        XCTAssertEqual(outline.tableColumn(withIdentifier: ArchiveOutlineController.sizeCol)?.isHidden, true, "the column still shows")
        menu.update()
        XCTAssertEqual(size.state, .off)
        menu.performActionForItem(at: menu.index(of: size))
        XCTAssertEqual(outline.tableColumn(withIdentifier: ArchiveOutlineController.sizeCol)?.isHidden, false, "the column stays hidden")
    }

    /// The name column stays first, as Finder's: it does not move, no column moves before it, and a saved layout with it
    /// elsewhere is put right when the list is set up.
    func testTheNameColumnStaysFirst() throws {
        let controller = try opened(try browsingArchive())
        defer { controller.close() }
        let outline = controller.list.outline
        let delegate = try XCTUnwrap(outline.delegate)
        XCTAssertEqual(delegate.outlineView?(outline, shouldReorderColumn: 0, toColumn: 3), false, "the name column moved")
        XCTAssertEqual(delegate.outlineView?(outline, shouldReorderColumn: 2, toColumn: 0), false, "a column moved before the name")
        XCTAssertEqual(delegate.outlineView?(outline, shouldReorderColumn: 2, toColumn: 4), true)
        outline.moveColumn(0, toColumn: 3)
        controller.list.keepNameFirst()
        XCTAssertEqual(outline.column(withIdentifier: ArchiveOutlineController.nameCol), 0, "the name column was left where it was")
    }

    /// A double click on a column's divider widens it to its widest text in view, as Finder's: the name column fits a
    /// long name whole, its folder's indentation included.
    func testADoubleClickOnADividerFitsTheWidestText() throws {
        let name = String(repeating: "a long name ", count: 8) + "end.txt"
        try write(Data(count: 10), "fit/folder/\(name)", year: 2020)
        let archive = workspace.path("fit.zip")
        create(archive, [workspace.path("fit/folder")], SevenZipBridge.CreateOptions(format: "zip"))
        let controller = ArchiveWindow.make()
        defer { controller.close() }
        controller.show()
        controller.open(archive)
        controller.window?.layoutIfNeeded()
        let outline = controller.list.outline
        let row = try XCTUnwrap((0..<outline.numberOfRows).first { (outline.item(atRow: $0) as? Node)?.name == name },
                                "the folder is not open")
        let width = try XCTUnwrap(outline.delegate?.outlineView?(outline, sizeToFitWidthOfColumn: 0),
                                  "a double click on the divider does nothing")
        outline.tableColumns[0].width = width
        outline.layoutSubtreeIfNeeded()
        let field = try XCTUnwrap((outline.view(atColumn: 0, row: row, makeIfNecessary: true) as? NSTableCellView)?.textField)
        field.superview?.layoutSubtreeIfNeeded()
        XCTAssertGreaterThanOrEqual(field.frame.width, field.intrinsicContentSize.width, "the long name is still cut")
    }
}
