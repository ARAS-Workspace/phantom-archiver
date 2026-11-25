import Quartz
import XCTest
@testable import PhantomArchiver

/// Quick Look on the list: the controller takes the panel from the responder chain, and the panel shows the latest
/// selection from one temporary copy at a time. The panel itself is never opened.
extension ArchiveWindowViewTests {
    /// Quick Look copies the files selected and nothing else, a folder selected with them left out, and keeps the
    /// password it was given for the window. Nothing checked either.
    func testQuickLookTakesTheFilesSelectedAndKeepsThePassword() throws {
        let path = workspace.path("locked.zip")
        var options = SevenZipBridge.CreateOptions(format: "zip")
        options.password = "pw"
        options.zipAES256 = true
        create(path, workspace.sources, options)
        let archive = ArchiveWindow.make()
        defer { archive.close() }
        archive.open(path)
        let list = try XCTUnwrap(archive.list)
        let file = try XCTUnwrap(archive.model.root.children.first { $0.name == "a.txt" })
        let folder = try XCTUnwrap(archive.model.root.children.first { $0.name == "sub" })
        archive.model.selection = [folder, file]
        var shown = false
        withEnvironment([.password: "pw"]) {
            list.prepareQuickLook { shown = true }
            XCTAssertTrue(Hosting.eventually(within: 30) { shown })
        }
        XCTAssertEqual(list.previewURLs.map(\.lastPathComponent), ["a.txt"])
        let copy = try XCTUnwrap(list.previewURLs.first).deletingLastPathComponent()
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: copy.path), ["a.txt"], "the folder was copied too")
        XCTAssertEqual(archive.model.password, "pw")
        XCTAssertTrue(archive.model.passwordAccepted)
    }

    /// Quick Look asks the responder chain for its controller from the list up: the list's controller is in it and
    /// takes the panel. The panel itself is never opened.
    func testQuickLookFindsTheListsControllerInTheResponderChain() throws {
        let archive = try shown()
        var chain: [NSResponder] = []
        var responder: NSResponder? = archive.list.outline
        while let current = responder {
            chain.append(current)
            responder = current.nextResponder
        }
        XCTAssertTrue(chain.contains { $0 === archive.list }, "\(chain.map { type(of: $0) })")
        XCTAssertTrue(chain.contains { $0 === archive.window }, "the list is not in the window")
        XCTAssertTrue(archive.list.acceptsPreviewPanelControl(nil))
    }

    /// Quick Look shows the files selected last, from one copy at a time: of two selections made one after the other only
    /// the later is shown and the copy of the earlier goes, a selection of folders alone shows nothing and lets the copy
    /// go, and so do the panel letting go, closing the archive and closing the window, also for a copy that comes after
    /// them. The extraction that ended last was shown whatever was selected, the panel kept a file on screen when only a
    /// folder was selected, and each copy stayed until the app quit.
    func testQuickLookShowsTheLatestSelectionFromOneCopy() throws {
        let archive = try shown()
        let list = try XCTUnwrap(archive.list)
        let temporary = FileManager.default.temporaryDirectory.path
        let listing = { Set((try? FileManager.default.contentsOfDirectory(atPath: temporary)) ?? []) }
        let before = listing()
        let copies = { listing().subtracting(before).filter { $0.hasPrefix("ql-") } }
        let file = try XCTUnwrap(archive.model.root.children.first { $0.name == "a.txt" })
        let folder = try XCTUnwrap(archive.model.root.children.first { $0.name == "sub" })
        let inner = try XCTUnwrap(folder.children.first { $0.name == "b.bin" })
        var shownTimes = 0
        func preview(_ nodes: [Node]) {
            archive.model.selection = nodes
            list.prepareQuickLook { shownTimes += 1 }
        }

        preview([file])
        preview([inner])
        XCTAssertTrue(Hosting.eventually(within: 30) { OperationCenter.running == 0 })
        XCTAssertEqual(shownTimes, 1, "an earlier selection was shown")
        XCTAssertEqual(list.previewURLs.map(\.lastPathComponent), ["b.bin"])
        XCTAssertEqual(copies().count, 1, "the copy of an earlier selection stayed")

        preview([folder])
        XCTAssertEqual(shownTimes, 2, "a folder alone left the panel as it was")
        XCTAssertEqual(list.previewURLs, [])
        XCTAssertEqual(copies().count, 0, "the copy stayed once nothing was shown")

        preview([file])
        XCTAssertTrue(Hosting.eventually(within: 30) { OperationCenter.running == 0 })
        XCTAssertEqual(copies().count, 1)
        list.endPreviewPanelControl(QLPreviewPanel.shared())
        XCTAssertEqual(copies().count, 0, "the copy stayed once the panel let go")

        preview([file])
        XCTAssertTrue(Hosting.eventually(within: 30) { OperationCenter.running == 0 })
        archive.perform(.closeArchive)
        XCTAssertEqual(copies().count, 0, "the copy stayed once the archive closed")

        func reopened() throws -> Node {
            archive.open(workspace.path("pack.zip"))
            return try XCTUnwrap(archive.model.root.children.first { $0.name == "a.txt" })
        }
        preview([try reopened()])
        archive.perform(.closeArchive)
        XCTAssertTrue(Hosting.eventually(within: 30) { OperationCenter.running == 0 })
        XCTAssertEqual(list.previewURLs, [], "a copy ready after the archive closed was shown")
        XCTAssertEqual(copies().count, 0, "a copy ready after the archive closed stayed")

        preview([try reopened()])
        XCTAssertTrue(Hosting.eventually(within: 30) { OperationCenter.running == 0 })
        XCTAssertEqual(copies().count, 1)
        archive.close()
        XCTAssertEqual(copies().count, 0, "the copy stayed once the window closed")
    }
}
