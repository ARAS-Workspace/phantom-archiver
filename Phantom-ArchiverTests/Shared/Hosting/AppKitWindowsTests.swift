import AppKit
import XCTest
@testable import PhantomArchiver

/// The windows the archive window opens, drawn by AppKit, as their content lays out in a window: every control shown
/// keeps 20 points from each edge, in each state of the window, the progress window with its log open too.
@MainActor
final class AppKitWindowsTests: XCTestCase {
    private let margin: CGFloat = 20

    /// Each window by name, made as the app makes it.
    private func windows() -> [(String, HostWindow)] {
        let progress = OperationProgress(action: "progress_compressing", archive: "/Volumes/External/Large Files.rar")
        progress.reached(item: "/Volumes/External/Large Files/Sonniss.com-GDC2026-GameAudioBundle4of5.zip")
        progress.reached(done: 50, of: 1_000)
        return [
            ("progress", ProgressWindow.make(progress)),
            ("Create Archive", CompressWindow.make(PreviewFixtures.form("/Users/me/Desktop/Fotoğraflar 2025.zip", .zip))),
            ("Settings", SettingsWindow.make(PreviewFixtures.settings(rarVersion: "7.23"))),
        ] + [
            ("error", PromptModel.error(title: .key("extract_failed_title"), detail: "Yedek.7z: CRC Failed",
                                        details: "ERROR: Data Error : belgeler/rapor.pdf\nArchives with Errors: 1")),
            ("password", PromptModel.password(archiveName: "Yedek.7z", wrong: false)),
            ("associations", PromptModel.question(Associations.question(firstLaunch: false))),
            ("overwrite", PromptModel.overwrite(existing: ["rapor.pdf", "tablo.numbers"], dest: "/Users/me/Masaüstü")),
            ("not again", PromptModel.question(QuickActions.placementQuestion)),
        ].map { ($0.0, PromptWindow.make($0.1)) }
    }

    func testEveryControlKeepsItsMarginFromTheEdges() throws {
        for (name, host) in windows() {
            host.present(.window)
            defer { host.dismiss() }
            let window = try XCTUnwrap(host.window)
            assertMargins(window, name)
            if name == "progress" {
                XCTAssertTrue(Hosting.press(loc.t("progress_details"), in: window))
                assertMargins(window, "progress with its log")
            }
        }
    }

    private func assertMargins(_ window: NSWindow, _ name: String, file: StaticString = #filePath, line: UInt = #line) {
        guard let content = window.contentView else { return XCTFail("\(name) has no content", file: file, line: line) }
        content.layoutSubtreeIfNeeded()
        let room = content.bounds.insetBy(dx: margin - 0.5, dy: margin - 0.5)
        let shown = controls(in: content)
        XCTAssertFalse(shown.isEmpty, "\(name) shows no control", file: file, line: line)
        for control in shown {
            let rect = content.convert(control.alignmentRect(forFrame: control.frame), from: control.superview)
            XCTAssertTrue(room.contains(rect), "\(name): \(type(of: control)) at \(rect) is within \(margin) points of an edge of \(content.bounds)",
                          file: file, line: line)
        }
    }

    /// The controls, images, bars and scroll views `view` shows, hidden ones left out.
    private func controls(in view: NSView) -> [NSView] {
        view.subviews.filter { !$0.isHidden }.flatMap { child -> [NSView] in
            child is NSControl || child is NSScrollView || child is NSProgressIndicator ? [child] : controls(in: child)
        }
    }
}
