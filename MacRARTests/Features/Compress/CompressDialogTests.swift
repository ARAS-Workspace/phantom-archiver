import XCTest
@testable import MacRAR

/// The Create Archive dialog names the file that will be written: rar writes a self-extracting archive as .sfx, so the
/// path field follows the SFX box as well as the format. Left with Esc or its close button, it creates nothing. Create
/// is not pressed here: it saves the choices in the user's settings.
final class CompressDialogTests: XCTestCase {
    func testArchiveNameFollowsTheFormatAndSfx() {
        XCTAssertEqual(CompressOptions.archivePath("/a/x.rar", format: .rar5, sfx: true), "/a/x.sfx")
        XCTAssertEqual(CompressOptions.archivePath("/a/x.sfx", format: .rar5, sfx: false), "/a/x.rar")
        XCTAssertEqual(CompressOptions.archivePath("/a/x.sfx", format: .sevenZip, sfx: true), "/a/x.7z")
        XCTAssertEqual(CompressOptions.archivePath("/a/x.7z", format: .rar5, sfx: true), "/a/x.sfx")
        // A name that already fits the format stays as the user wrote it
        XCTAssertEqual(CompressOptions.archivePath("/a/x.tgz", format: .tgz, sfx: false), "/a/x.tgz")
        XCTAssertEqual(CompressOptions.archivePath("/a/x.rar", format: .rar5, sfx: false), "/a/x.rar")
    }

    private func views<T: NSView>(_ type: T.Type, in root: NSView?) -> [T] {
        guard let root else { return [] }
        return root.subviews.flatMap { child in [child].compactMap { $0 as? T } + views(type, in: child) }
    }

    func testSfxBoxRenamesTheArchive() throws {
        var options = CompressOptions(archivePath: "/a/x.rar")
        options.format = .rar5
        let dialog = CompressDialog(options: options, itemCount: 1)
        let content = try XCTUnwrap(dialog.window?.contentView)
        let path = try XCTUnwrap(views(NSTextField.self, in: content).first { $0.stringValue == "/a/x.rar" })
        let sfx = try XCTUnwrap(views(NSButton.self, in: content).first { $0.title == loc.t("compress_sfx") })
        XCTAssertTrue(sfx.isEnabled)

        sfx.performClick(nil)
        XCTAssertEqual(path.stringValue, "/a/x.sfx")
        sfx.performClick(nil)
        XCTAssertEqual(path.stringValue, "/a/x.rar")

        sfx.performClick(nil)
        let format = try XCTUnwrap(views(NSPopUpButton.self, in: content).first { $0.itemTitles.contains("7z") })
        format.selectItem(withTitle: "7z")
        XCTAssertTrue(NSApp.sendAction(try XCTUnwrap(format.action), to: format.target, from: format))
        XCTAssertEqual(path.stringValue, "/a/x.7z")
    }

    /// Browse asks for a save panel that starts in the archive's folder with its name; cancelled, it leaves the path
    /// as it was.
    func testBrowseAsksForASavePanel() throws {
        var options = CompressOptions(archivePath: "/a/x.zip")
        options.format = .zip
        let dialog = CompressDialog(options: options, itemCount: 1)
        let content = try XCTUnwrap(dialog.window?.contentView)
        let path = try XCTUnwrap(views(NSTextField.self, in: content).first { $0.stringValue == "/a/x.zip" })
        let browse = try XCTUnwrap(views(NSButton.self, in: content).first { $0.title == loc.t("compress_browse") })
        let screen = UnseenScreen()
        withPrompter(screen) { browse.performClick(nil) }
        XCTAssertEqual(screen.reached, [
            .choose(Panel(kind: .save, title: loc.t("compress_save_panel_title"), directory: URL(fileURLWithPath: "/a"), name: "x.zip")),
        ])
        XCTAssertEqual(path.stringValue, "/a/x.zip")
    }

    /// The path chosen in Browse's save panel goes into the path field (MACRAR_DEBUG_CHOOSE answers the panel).
    func testBrowseTakesThePathChosen() throws {
        setDebugAnswers()
        defer { clearDebugAnswers() }
        var options = CompressOptions(archivePath: "/a/x.zip")
        options.format = .zip
        let dialog = CompressDialog(options: options, itemCount: 1)
        let content = try XCTUnwrap(dialog.window?.contentView)
        let path = try XCTUnwrap(views(NSTextField.self, in: content).first { $0.stringValue == "/a/x.zip" })
        let browse = try XCTUnwrap(views(NSButton.self, in: content).first { $0.title == loc.t("compress_browse") })
        withEnvironment(["MACRAR_DEBUG_CHOOSE": "/b/çıktı.zip"]) {
            XCTAssertEqual(printed { browse.performClick(nil) }, "choose \(loc.t("compress_save_panel_title"))\n")
        }
        XCTAssertEqual(path.stringValue, "/b/çıktı.zip")
    }

    /// Runs a Create Archive window modally, unseen, with `action` done to it once it is up: what it returned, if the
    /// run ended by itself.
    @MainActor
    private func leave(by action: @escaping @MainActor (NSWindow) -> Void) -> CompressOptions?? {
        let dialog = CompressDialog(options: CompressOptions(archivePath: NSTemporaryDirectory() + "unwritten.zip"), itemCount: 1)
        defer { dialog.close() }
        var returned: CompressOptions??
        Hosting.whileModal(action, run: { returned = .some(dialog.run()) })
        return returned
    }

    @MainActor
    func testEscCancels() {
        let returned = leave { _ = Hosting.press(.escape, in: $0) }
        XCTAssertEqual(returned.map { $0 == nil }, true)
    }

    /// The close button cancels, as Esc does. It took the window off the screen and left the app in its modal run,
    /// with no window to answer.
    @MainActor
    func testTheCloseButtonCancelsIsAKnownIssue() {
        XCTExpectFailure("the window goes and the modal run goes on") {
            let returned = leave { $0.performClose(nil) }
            XCTAssertEqual(returned.map { $0 == nil }, true)
        }
    }
}
