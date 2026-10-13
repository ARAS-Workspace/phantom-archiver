import SwiftUI
import UniformTypeIdentifiers
import XCTest
@testable import PhantomArchiver

/// The window an operation shows while it runs: never for one that finishes at once (a window ordered in and out
/// within a few milliseconds left the next result alert returning without the user), a window titled with the app's
/// name, or a sheet on the archive window, until the operation ends; Esc stops the operation once; the icon is the
/// archive's own or its type's; and an operation lets go of its window and what it showed once it ends.
@MainActor
final class ProgressWindowTests: XCTestCase {
    private typealias Window = Hosted<OperationProgress, OperationProgressView>

    private func progress() -> OperationProgress { OperationProgress(action: "progress_testing", archive: "/tmp/a.zip") }

    private func wait(until done: () -> Bool) {
        let end = Date(timeIntervalSinceNow: 30)
        while !done(), Date() < end { Hosting.spin(0.05) }
    }

    func testAnInstantOperationNeverShowsTheWindow() throws {
        let window = ProgressWindow.present(progress(), on: nil)
        let shown = try XCTUnwrap(window.window)
        XCTAssertFalse(shown.isVisible, "the window went on screen before the operation had run for showDelay")
        window.dismiss()
        Hosting.spin(ProgressWindow.showDelay + 0.3)
        XCTAssertFalse(shown.isVisible)
        XCTAssertEqual(window.presentations, 0)
    }

    func testALongOperationShowsAWindowUntilItEnds() throws {
        let window = ProgressWindow.present(progress(), on: nil)
        Hosting.spin(ProgressWindow.showDelay + 0.3)
        let shown = try XCTUnwrap(window.window)
        XCTAssertTrue(shown.isVisible)
        XCTAssertEqual(shown.title, AppInfo.name)
        XCTAssertFalse(shown.styleMask.contains(.closable), "the operation ends the window, not its close button")
        window.dismiss()
        XCTAssertFalse(shown.isVisible)
    }

    func testOnAVisibleArchiveWindowItIsASheet() throws {
        let host = Hosting.unseenWindow(NSViewController())
        defer { host.close() }
        let window = ProgressWindow.present(progress(), on: host)
        Hosting.spin(ProgressWindow.showDelay + 0.3)
        XCTAssertNotNil(window.window)
        XCTAssertTrue(host.attachedSheet === window.window)
        window.dismiss()
        XCTAssertNil(host.attachedSheet)
    }

    /// Esc presses the stop button, which stops the operation once and then stays pressed.
    func testEscStopsTheOperationOnce() throws {
        let progress = progress()
        var stopped = 0
        progress.onCancel = { stopped += 1 }
        let window = ProgressWindow.present(progress, on: nil)
        defer { window.dismiss() }
        Hosting.spin(ProgressWindow.showDelay + 0.3)
        let shown = try XCTUnwrap(window.window)
        XCTAssertTrue(Hosting.press(.escape, in: shown), "Esc reached no button")
        XCTAssertEqual(stopped, 1)
        XCTAssertTrue(progress.isCancelling)
        Hosting.spin(0.1)
        XCTAssertFalse(Hosting.press(.escape, in: shown), "the stop button took Esc again")
        XCTAssertEqual(stopped, 1)
    }

    /// A compression in two steps names its archive and the step it is on: the tar, then its compression.
    func testACompressionNamesItsArchiveAndItsStep() throws {
        setDebugAnswers()
        defer { clearDebugAnswers() }
        let workspace = try Workspace()
        var options = CompressOptions(archivePath: workspace.path("two steps.tar.gz"))
        options.format = .tgz
        var titles: [String] = []
        var done = false
        Ops.compress(items: workspace.sources, options: options, host: nil) { _, _ in done = true }
        while !done {
            if let progress = (HostWindow.registered.last as? Window)?.model, titles.last != progress.title(loc) {
                titles.append(progress.title(loc))
            }
            Hosting.spin(0.001)
        }
        XCTAssertEqual(titles, [loc.t("progress_packing", "two steps.tar.gz") + " (1/2)",
                                loc.t("progress_compressing", "two steps.tar.gz") + " (2/2)"])
    }

    /// The view draws in the language of the manager it is given, whatever the app's: a preview in Turkish, or a window
    /// following a switch, reads no text from the app's own manager.
    func testTheViewDrawsInTheLanguageItIsGiven() throws {
        let language = loc.current
        let saved = UserDefaults.standard.object(forKey: LocalizationManager.defaultsKey)
        defer {
            loc.current = language
            UserDefaults.standard.set(saved, forKey: LocalizationManager.defaultsKey)
        }
        let turkish = LocalizationManager.preview(.tr)
        var drawn: [NSBitmapImageRep] = []
        for app in [LocalizationManager.Language.en, .tr] {
            loc.current = app
            let progress = PreviewFixtures.cancelling()
            let view = OperationProgressView(model: progress, icon: NSImage(), showsDetails: true).environment(turkish)
            drawn.append(try Hosting.image(view))
        }
        assertSameImage(drawn[0], drawn[1], "the view read the app's language")
    }

    /// The items done start at the top of their box while they fit in it, and once they do not, the last is in sight
    /// at its bottom: a single item sat at the bottom of an empty box.
    func testTheLogStartsAtTheTopAndKeepsTheLastInSight() throws {
        let one = try drawnInAWindow(ItemLog(items: ["a.txt"]))
        XCTAssertTrue(inked(one, rows: 6...22), "a single item is not at the top")
        XCTAssertFalse(inked(one, rows: 88...104), "a single item is at the bottom")
        let last = String(repeating: "W", count: 40)
        let many = try drawnInAWindow(ItemLog(items: Array(repeating: "x", count: 30) + [last]))
        XCTAssertTrue(inked(many, rows: 88...104, from: 0.5), "the last item is not in sight at the bottom")
    }

    /// The log 400 points wide in a window no one sees: drawn without one, a scroll view ignores its anchors.
    private func drawnInAWindow(_ log: ItemLog) throws -> NSBitmapImageRep {
        let window = Hosting.unseenWindow(NSHostingController(rootView: log.frame(width: 400)))
        defer { window.close() }
        let content = try XCTUnwrap(window.contentView)
        Hosting.spin(0.2)
        return try Hosting.image(of: content, size: CGSize(width: 400, height: 110))
    }

    /// Whether anything is drawn in the rows (points from the top) from `from` of the width on, away from the border.
    private func inked(_ image: NSBitmapImageRep, rows: ClosedRange<Int>, from: Double = 0) -> Bool {
        let scale = Double(image.pixelsHigh) / 110
        guard let background = image.colorAt(x: image.pixelsWide * 3 / 4, y: image.pixelsHigh / 2) else { return false }
        let left = max(4, Int(Double(image.pixelsWide) * from))
        for row in Int(Double(rows.lowerBound) * scale)...Int(Double(rows.upperBound) * scale) {
            for column in left..<(image.pixelsWide - 4) {
                guard let color = image.colorAt(x: column, y: row) else { continue }
                if abs(color.redComponent - background.redComponent) > 0.1 { return true }
            }
        }
        return false
    }

    /// An archive with an icon of its own, here a red square, shows it; one still to be made shows its type's.
    func testTheIconIsTheArchivesOwnOrItsTypes() throws {
        let workspace = try Workspace()
        let archive = workspace.path("own.7z")
        update(archive, workspace.sources, SevenZipBridge.UpdateOptions(format: "7z"))
        let red = NSImage(size: NSSize(width: 64, height: 64), flipped: false) { rect in
            NSColor.red.setFill()
            rect.fill()
            return true
        }
        XCTAssertTrue(NSWorkspace.shared.setIcon(red, forFile: archive, options: []))
        let type = try pixels(NSWorkspace.shared.icon(for: XCTUnwrap(UTType(filenameExtension: "7z"))))
        XCTAssertEqual(try pixels(ProgressWindow.icon(for: archive)), try pixels(NSWorkspace.shared.icon(forFile: archive)))
        XCTAssertNotEqual(try pixels(ProgressWindow.icon(for: archive)), type, "the archive's own icon")
        XCTAssertEqual(try pixels(ProgressWindow.icon(for: workspace.path("to be made.7z"))), type)
    }

    /// The image drawn at 32 × 32 points.
    private func pixels(_ image: NSImage) throws -> Data {
        let rep = try XCTUnwrap(NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 32, pixelsHigh: 32, bitsPerSample: 8,
                                                 samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                                                 bytesPerRow: 0, bitsPerPixel: 0))
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        image.draw(in: NSRect(x: 0, y: 0, width: 32, height: 32))
        return Data(bytes: try XCTUnwrap(rep.bitmapData), count: rep.bytesPerRow * rep.pixelsHigh)
    }

    /// An operation shows its action on its archive, and lets go of its window and of what it showed once it ends,
    /// through 7-Zip and through rar when it is fetched: the window and the job held each other, so every operation
    /// left its window behind, with the name of every file it worked on.
    func testAnOperationShowsItsArchiveAndLetsGoOfItsWindow() throws {
        setDebugAnswers()
        defer { clearDebugAnswers() }
        let workspace = try Workspace()
        let archive = workspace.path("kept.zip")
        update(archive, workspace.sources, SevenZipBridge.UpdateOptions(format: "zip"))
        guard case .ok(let info) = ArchiveReader.list(archive, password: nil) else { return XCTFail("\(archive) does not list") }
        weak var window: Window?
        weak var progress: OperationProgress?
        var tested = false
        _ = printed {
            autoreleasepool {
                Ops.test(info: info, password: nil, host: nil) { _, _ in tested = true }
                window = HostWindow.registered.last as? Window
                progress = window?.model
            }
            XCTAssertEqual(progress?.action, "progress_testing")
            XCTAssertEqual(progress?.archive, archive)
            wait { tested }
        }
        XCTAssertTrue(tested)
        Hosting.spin(0.3)
        XCTAssertNil(window, "the 7-Zip operation kept its window")
        XCTAssertNil(progress, "the 7-Zip operation kept what it showed")

        guard let rar = try? RarTool.locate() else { return }
        let defaults = UserDefaults.standard
        let arguments = defaults.volatileDomain(forName: UserDefaults.argumentDomain)
        defaults.removeVolatileDomain(forName: UserDefaults.argumentDomain)
        defaults.setVolatileDomain(arguments.merging(["RarPath": rar.url.path]) { $1 }, forName: UserDefaults.argumentDomain)
        defer {
            defaults.removeVolatileDomain(forName: UserDefaults.argumentDomain)
            defaults.setVolatileDomain(arguments, forName: UserDefaults.argumentDomain)
        }
        var ran = false
        autoreleasepool {
            let shown = OperationProgress(action: "progress_testing", archive: archive)
            progress = shown
            Ops.runRar(shown, args: ["-iver"], host: nil) { _ in ran = true }
            window = HostWindow.registered.last as? Window
        }
        wait { ran }
        XCTAssertTrue(ran)
        Hosting.spin(0.3)
        XCTAssertNil(window, "the rar operation kept its window")
        XCTAssertNil(progress, "the rar operation kept what it showed")
    }
}
