import XCTest
@testable import PhantomArchiver

/// Dragging items inside the archive window moves them, as Finder's list does: onto a folder's row into that folder,
/// onto a file's row into the file's folder, onto the empty part of the list to the top. A drop that would change
/// nothing, every item already there or a folder into itself, is refused before anything is written. A drag out to
/// Finder and a drop from Finder go on as before. The window is never shown; the drags are the list's own delegate
/// calls, with a dragging info of the test's own.
@MainActor
final class ArchiveWindowMoveTests: XCTestCase {
    /// What a drag hands the list: its source and its pasteboard.
    @MainActor
    private final class Dragging: NSObject, @MainActor NSDraggingInfo {
        let draggingSource: Any?
        let draggingPasteboard: NSPasteboard

        init(source: Any?, pasteboard: NSPasteboard) {
            draggingSource = source
            draggingPasteboard = pasteboard
        }

        var draggingDestinationWindow: NSWindow? { nil }
        var draggingSourceOperationMask: NSDragOperation { [.move, .copy] }
        var draggingLocation: NSPoint { .zero }
        var draggedImageLocation: NSPoint { .zero }
        var draggedImage: NSImage? { nil }
        var draggingSequenceNumber: Int { 1 }
        func slideDraggedImage(to screenPoint: NSPoint) {}
        var draggingFormation: NSDraggingFormation = .default
        var animatesToDestination = false
        var numberOfValidItemsForDrop = 1
        func enumerateDraggingItems(options enumOpts: NSDraggingItemEnumerationOptions = [], for view: NSView?,
                                    classes classArray: [AnyClass], searchOptions: [NSPasteboard.ReadingOptionKey: Any] = [:],
                                    using block: (NSDraggingItem, Int, UnsafeMutablePointer<ObjCBool>) -> Void) {}
        var springLoadingHighlight: NSSpringLoadingHighlight { .none }
        func resetSpringLoading() {}
    }

    private var workspace: Workspace!

    override func setUpWithError() throws {
        workspace = try Workspace()
        for (path, text) in [("docs/a.txt", "a"), ("docs/sub/b.txt", "bb"), ("top.txt", "top"), ("x/keep.txt", "keep")] {
            let url = workspace.url("tree/\(path)")
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data(text.utf8).write(to: url)
        }
        setDebugAnswers()
    }

    override func tearDown() {
        clearDebugAnswers()
        workspace = nil
    }

    private func opened() throws -> ArchiveWindow {
        let zip = workspace.path("tree.zip")
        update(zip, ["docs", "top.txt", "x"].map { workspace.path("tree/\($0)") }, SevenZipBridge.UpdateOptions(format: "zip"))
        let controller = ArchiveWindow.make()
        addTeardownBlock { controller.close() }
        controller.open(zip)
        controller.list.outline.expandItem(nil, expandChildren: true)
        return controller
    }

    private func node(_ path: String, in controller: ArchiveWindow) throws -> Node {
        let outline = controller.list.outline
        return try XCTUnwrap((0..<outline.numberOfRows).compactMap { outline.item(atRow: $0) as? Node }.first { $0.path == path }, path)
    }

    /// Starts a drag of the items at `paths` from the list, as AppKit does, and returns what the drag carries.
    private func drag(_ paths: [String], in controller: ArchiveWindow) throws -> Dragging {
        let list = try XCTUnwrap(controller.list)
        let nodes = try paths.map { try node($0, in: controller) }
        list.outlineView(list.outline, draggingSession: NSDraggingSession(), willBeginAt: .zero, forItems: nodes)
        let pasteboard = NSPasteboard(name: NSPasteboard.Name("Phantom-ArchiverTests-\(UUID().uuidString)"))
        addTeardownBlock { pasteboard.releaseGlobally() }
        pasteboard.clearContents()
        pasteboard.writeObjects(nodes.compactMap { list.outlineView(list.outline, pasteboardWriterForItem: $0) })
        return Dragging(source: list.outline, pasteboard: pasteboard)
    }

    /// What the list answers for a drop of `dragging` onto `item` at `index`, and where it puts the drop.
    private func validate(_ dragging: Dragging, onto item: Node?, index: Int = NSOutlineViewDropOnItemIndex,
                          in controller: ArchiveWindow) -> NSDragOperation {
        controller.list.outlineView(controller.list.outline, validateDrop: dragging, proposedItem: item, proposedChildIndex: index)
    }

    private func names(_ controller: ArchiveWindow) -> Set<String> {
        Set((controller.model.info?.entries ?? []).map { $0.name.hasSuffix("/") ? String($0.name.dropLast()) : $0.name })
    }

    /// The drag carries the items' own type, besides the file promises Finder reads, so the list takes it as a move.
    func testADragCarriesTheArchivesItemsAndStillPromisesFiles() throws {
        let controller = try opened()
        let dragging = try drag(["top.txt"], in: controller)
        let types = dragging.draggingPasteboard.types ?? []
        XCTAssertTrue(types.contains(.archiveItem), "\(types)")
        XCTAssertTrue(types.contains(NSPasteboard.PasteboardType("com.apple.NSFilePromiseItemMetaData")), "\(types)")
        XCTAssertTrue(controller.list.outline.registeredDraggedTypes.contains(.archiveItem))
        let outline = controller.list.outline
        XCTAssertEqual(outline.draggingSession(NSDraggingSession(), sourceOperationMaskFor: .withinApplication), .move)
        XCTAssertEqual(outline.draggingSession(NSDraggingSession(), sourceOperationMaskFor: .outsideApplication), .copy)
    }

    /// Onto a folder's row: into that folder. Onto a file's row: into its folder, which the list highlights. Onto the
    /// empty part of the list or between top rows: to the top.
    func testTheDropGoesIntoTheFolderUnderIt() throws {
        let controller = try opened()
        let list = try XCTUnwrap(controller.list)
        let dragging = try drag(["top.txt"], in: controller)
        XCTAssertEqual(validate(dragging, onto: try node("x", in: controller), in: controller), .move)
        XCTAssertEqual(list.dropFolder, "x")
        XCTAssertEqual(validate(dragging, onto: try node("docs/sub/b.txt", in: controller), in: controller), .move)
        XCTAssertEqual(list.dropFolder, "docs/sub")
        let inner = try drag(["docs/sub/b.txt"], in: controller)
        XCTAssertEqual(validate(inner, onto: nil, index: 2, in: controller), .move)
        XCTAssertEqual(list.dropFolder, "")
        XCTAssertEqual(validate(inner, onto: try node("top.txt", in: controller), in: controller), .move, "a top file's row is the top")
        XCTAssertEqual(list.dropFolder, "")
        // The top is no row of the list, so the drop is set on none
        XCTAssertNil(ArchiveOutlineController.folder(under: try node("top.txt", in: controller)))
    }

    /// Nothing to do, every item already in the folder, or a folder dropped into itself: refused, nothing written.
    func testADropThatWouldChangeNothingIsRefused() throws {
        let controller = try opened()
        let docs = try drag(["docs"], in: controller)
        XCTAssertEqual(validate(docs, onto: try node("docs", in: controller), in: controller), [])
        XCTAssertEqual(validate(docs, onto: try node("docs/sub", in: controller), in: controller), [])
        XCTAssertEqual(validate(docs, onto: try node("docs/a.txt", in: controller), in: controller), [])
        let top = try drag(["top.txt"], in: controller)
        XCTAssertEqual(validate(top, onto: nil, in: controller), [])
    }

    /// Dropped, the items move, the folder they went into opens, and they are selected there.
    func testDroppedItemsMoveAndAreSelectedWhereTheyWent() throws {
        let controller = try opened()
        let dragging = try drag(["top.txt", "docs/sub"], in: controller)
        let target = try node("x", in: controller)
        XCTAssertEqual(validate(dragging, onto: target, in: controller), .move)
        XCTAssertTrue(controller.list.outlineView(controller.list.outline, acceptDrop: dragging, item: target,
                                                  childIndex: NSOutlineViewDropOnItemIndex))
        XCTAssertTrue(Hosting.eventually { self.names(controller).contains("x/top.txt") }, "\(names(controller))")
        XCTAssertTrue(names(controller).isSuperset(of: ["x/top.txt", "x/sub", "x/sub/b.txt"]))
        XCTAssertFalse(names(controller).contains("top.txt") || names(controller).contains("docs/sub"))
        XCTAssertEqual(Set(controller.list.selectedNodes().map(\.path)), ["x/top.txt", "x/sub"])
        XCTAssertEqual(Set(controller.model.selection.map(\.path)), ["x/top.txt", "x/sub"])
    }

    /// A drop from Finder still adds the files, and a drag out of another archive's window is not taken as a move.
    func testDropsFromOutsideAreNotMoves() throws {
        let controller = try opened()
        let pasteboard = NSPasteboard(name: NSPasteboard.Name("Phantom-ArchiverTests-\(UUID().uuidString)"))
        defer { pasteboard.releaseGlobally() }
        pasteboard.clearContents()
        pasteboard.writeObjects([workspace.url("tree/top.txt") as NSURL])
        XCTAssertEqual(validate(Dragging(source: nil, pasteboard: pasteboard), onto: try node("x", in: controller), in: controller), .copy)
        let other = try opened()
        let elsewhere = try drag(["top.txt"], in: other)
        XCTAssertEqual(validate(elsewhere, onto: try node("x", in: controller), in: controller), [])
    }
}
