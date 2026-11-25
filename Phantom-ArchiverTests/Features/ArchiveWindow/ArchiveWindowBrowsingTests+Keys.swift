import XCTest
@testable import PhantomArchiver

/// The list's keys that AppKit's outline does not give, as in Finder's list: ⌘→ and ⌘← open and close the folders
/// selected, Return and Enter open what is selected and Space looks at it.
extension ArchiveWindowBrowsingTests {
    private func press(_ characters: String, code: UInt16, modifiers: NSEvent.ModifierFlags = [], in outline: NSOutlineView) throws {
        outline.keyDown(with: try XCTUnwrap(NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: modifiers, timestamp: ProcessInfo.processInfo.systemUptime,
            windowNumber: 0, context: nil, characters: characters, charactersIgnoringModifiers: characters, isARepeat: false,
            keyCode: code)))
    }

    /// Return and Enter open what is selected (decision Ç8): a folder is gone into, a file opens in its app. Space shows
    /// Quick Look, whose panel a test never opens: what Space reaches is the list's own. No test sent these keys.
    func testReturnAndEnterOpenTheSelectionAndSpaceLooksAtIt() throws {
        let archive = try browsingArchive()
        // The copies the files open from are this process's, removed here: the test host does not quit as the app does
        let temporary = FileManager.default.temporaryDirectory.path
        let copies = { Set((try? FileManager.default.contentsOfDirectory(atPath: temporary)) ?? []).filter { $0.hasPrefix("open-\(getpid())-") } }
        let before = copies()
        defer { for name in copies().subtracting(before) { try? FileManager.default.removeItem(atPath: "\(temporary)/\(name)") } }
        for (key, code) in [("\r", UInt16(36)), ("\u{3}", UInt16(76))] {
            let controller = try opened(archive)
            defer { controller.close() }
            let outline = controller.list.outline
            try pick(["a-folder"], in: controller)
            try press(key, code: code, in: outline)
            XCTAssertEqual(controller.model.folder.path, "a-folder", "\(code) did not go into the folder")

            let output = try printed {
                controller.perform(.goBack)
                try pick(["small.txt"], in: controller)
                try press(key, code: code, in: outline)
                XCTAssertTrue(Hosting.eventually(within: 10) { OperationCenter.running == 0 })
                XCTAssertTrue(Hosting.drainLater())
            }
            XCTAssertTrue(output.contains("open file://") && output.contains("small.txt"), "\(code): \(output)")

            var looked = 0
            outline.onSpace = { looked += 1 }
            try press(" ", code: 49, in: outline)
            XCTAssertEqual(looked, 1, "Space did not reach Quick Look")
        }
    }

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
