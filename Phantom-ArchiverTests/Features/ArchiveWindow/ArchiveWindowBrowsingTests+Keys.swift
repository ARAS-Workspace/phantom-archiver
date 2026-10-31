import XCTest
@testable import PhantomArchiver

/// The list's keys that AppKit's outline does not give, as in Finder's list: ⌘→ and ⌘← open and close the folders
/// selected.
extension ArchiveWindowBrowsingTests {
    /// ⌘→ opens the folders selected and ⌘← closes them, as in Finder's list; a file selected among them stays as it is.
    func testCommandArrowsOpenAndCloseTheFoldersSelected() throws {
        let controller = try opened(try browsingArchive())
        defer { controller.close() }
        let outline = controller.list.outline
        func press(_ key: Int) throws {
            let characters = String(try XCTUnwrap(UnicodeScalar(UInt32(key))))
            outline.keyDown(with: try XCTUnwrap(NSEvent.keyEvent(
                with: .keyDown, location: .zero, modifierFlags: [.command, .numericPad, .function],
                timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: 0, context: nil, characters: characters,
                charactersIgnoringModifiers: characters, isARepeat: false, keyCode: key == NSRightArrowFunctionKey ? 124 : 123)))
        }
        try pick(["a-folder", "b-folder", "small.txt"], in: controller)
        try press(NSRightArrowFunctionKey)
        XCTAssertEqual(openFolders(controller), ["a-folder", "b-folder"], "⌘→ did not open the folders selected")
        try press(NSLeftArrowFunctionKey)
        XCTAssertEqual(openFolders(controller), [], "⌘← did not close them")
    }
}
