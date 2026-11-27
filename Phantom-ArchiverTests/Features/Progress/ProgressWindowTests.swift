import AppKit
import UniformTypeIdentifiers
import XCTest
@testable import PhantomArchiver

/// The window an operation shows while it runs: never for one that finishes at once (a window ordered in and out
/// within a few milliseconds left the next result alert returning without the user), a window titled with the app's
/// name, or a sheet on the archive window, until the operation ends; Esc stops the operation once; Details opens the
/// log of the items done and the window grows to show it; the icon is the archive's own or its type's; and an
/// operation lets go of its window and what it showed once it ends.
@MainActor
final class ProgressWindowTests: XCTestCase {
    private typealias Window = HostedAppKit<OperationProgress>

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
        let shown = try XCTUnwrap(window.window)
        XCTAssertTrue(Hosting.eventually { shown.isVisible })
        XCTAssertEqual(shown.title, AppInfo.name)
        XCTAssertFalse(shown.styleMask.contains(.closable), "the operation ends the window, not its close button")
        window.dismiss()
        XCTAssertFalse(shown.isVisible)
    }

    func testOnAVisibleArchiveWindowItIsASheet() throws {
        let host = Hosting.unseenWindow(NSViewController())
        defer { host.close() }
        let window = ProgressWindow.present(progress(), on: host)
        XCTAssertNotNil(window.window)
        XCTAssertTrue(Hosting.eventually { host.attachedSheet === window.window })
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
        let shown = try XCTUnwrap(window.window)
        XCTAssertTrue(Hosting.eventually { shown.isVisible })
        XCTAssertTrue(Hosting.press(.escape, in: shown), "Esc reached no button")
        XCTAssertEqual(stopped, 1)
        XCTAssertTrue(progress.isCancelling)
        Hosting.spin(0.1)
        XCTAssertFalse(Hosting.press(.escape, in: shown), "the stop button took Esc again")
        XCTAssertEqual(stopped, 1)
    }

    /// A compression in two steps names its archive and the step it is on: the tar, then its compression. Each step has
    /// a window of its own, whose title is read as it closes; polled every millisecond, the window of a step quick to
    /// end came and went unseen under load. The compression has 120 s to end; it had no limit.
    func testACompressionNamesItsArchiveAndItsStep() throws {
        setDebugAnswers()
        defer { clearDebugAnswers() }
        let workspace = try Workspace()
        let path = workspace.path("two steps.tar.gz")
        var options = CompressOptions(archivePath: path)
        options.format = .tgz
        var titles: [String] = []
        let closing = NotificationCenter.default.addObserver(forName: NSWindow.willCloseNotification, object: nil, queue: nil) { note in
            MainActor.assumeIsolated {
                let progress = ((note.object as? NSWindow)?.windowController as? Window)?.model
                if let progress, progress.archive == path { titles.append(progress.title(loc)) }
            }
        }
        defer { NotificationCenter.default.removeObserver(closing) }
        var done = false
        Ops.compress(items: workspace.sources, options: options, host: nil) { _, _ in done = true }
        XCTAssertTrue(Hosting.eventually(within: 120) { done }, "the compression did not end")
        XCTAssertEqual(titles, [loc.t("progress_packing", "two steps.tar.gz") + " (1/2)",
                                loc.t("progress_compressing", "two steps.tar.gz") + " (2/2)"])
    }

    /// The view draws in the language of the manager it is given, whatever the app's: a preview in Turkish, or a window
    /// following a switch, reads no text from the app's own manager.
    func testTheViewDrawsInTheLanguageItIsGiven() throws {
        let language = loc.current
        let saved = Prefs.defaults.object(forKey: LocalizationManager.defaultsKey)
        defer {
            loc.current = language
            Prefs.defaults.set(saved, forKey: LocalizationManager.defaultsKey)
        }
        let turkish = LocalizationManager.preview(.tr)
        var drawn: [NSBitmapImageRep] = []
        for app in [LocalizationManager.Language.en, .tr] {
            loc.current = app
            let progress = PreviewFixtures.cancelling()
            let view = OperationProgressController(model: progress, icon: NSImage(), showsDetails: true, localization: turkish).view
            drawn.append(try Hosting.image(of: view))
        }
        assertSameImage(drawn[0], drawn[1], "the view read the app's language")
    }

    /// The items done start at the top of their box while they fit in it, and once they do not, the last is in sight
    /// at its bottom: a single item sat at the bottom of an empty box.
    func testTheLogStartsAtTheTopAndKeepsTheLastInSight() throws {
        let one = try drawnInAWindow(["a.txt"])
        XCTAssertTrue(inked(one, rows: 6...22), "a single item is not at the top")
        XCTAssertFalse(inked(one, rows: 88...104), "a single item is at the bottom")
        let last = String(repeating: "W", count: 40)
        let many = try drawnInAWindow(Array(repeating: "x", count: 30) + [last])
        XCTAssertTrue(inked(many, rows: 88...104, from: 0.5), "the last item is not in sight at the bottom")
    }

    /// A log of `items`, 400 points wide, in a window no one sees, where its text view lays out and scrolls.
    private func drawnInAWindow(_ items: [String]) throws -> NSBitmapImageRep {
        let content = NSViewController()
        content.view = NSView(frame: CGRect(x: 0, y: 0, width: 400, height: 110))
        let log = ItemLogView()
        log.frame = content.view.bounds
        content.view.addSubview(log)
        let window = Hosting.unseenWindow(content)
        defer { window.close() }
        log.show(items)
        Hosting.spin(0.2)
        return try Hosting.image(of: log, size: CGSize(width: 400, height: 110))
    }

    /// Each item takes one line of the log, a long path shortened in its middle rather than wrapped.
    func testEachItemTakesOneLine() throws {
        let items = ["/Volumes/External/Test - Large Files/Sonniss.com-GDC2026-GameAudioBundle4of5.zip", "a.txt"]
        let content = NSViewController()
        content.view = NSView(frame: CGRect(x: 0, y: 0, width: 358, height: 110))
        let log = ItemLogView()
        log.frame = content.view.bounds
        content.view.addSubview(log)
        let window = Hosting.unseenWindow(content)
        defer { window.close() }
        log.show(items)
        let text = try XCTUnwrap(log.documentView as? NSTextView)
        let layout = try XCTUnwrap(text.layoutManager)
        layout.ensureLayout(for: try XCTUnwrap(text.textContainer))
        var lines = 0
        layout.enumerateLineFragments(forGlyphRange: NSRange(location: 0, length: layout.numberOfGlyphs)) { _, _, _, _, _ in lines += 1 }
        XCTAssertEqual(lines, items.count)
    }

    /// Details opens the log of the items done, and the window grows to show it; pressed again, it closes the log.
    func testDetailsShowsTheLog() throws {
        let progress = progress()
        progress.reached(item: "rapor.pdf")
        let window = ProgressWindow.make(progress)
        window.present(.window)
        defer { window.dismiss() }
        let shown = try XCTUnwrap(window.window)
        let log = try XCTUnwrap(views(ItemLogView.self, in: shown.contentView).first)
        XCTAssertTrue(log.isHidden, "the log is open from the start")
        let height = shown.contentLayoutRect.height
        XCTAssertTrue(Hosting.press(loc.t("progress_details"), in: shown))
        XCTAssertFalse(log.isHidden)
        XCTAssertGreaterThan(shown.contentLayoutRect.height, height + 100, "the window did not grow")
        XCTAssertEqual((log.documentView as? NSTextView)?.string, "rapor.pdf")
        XCTAssertTrue(Hosting.press(loc.t("progress_details"), in: shown))
        XCTAssertTrue(log.isHidden)
        XCTAssertEqual(shown.contentLayoutRect.height, height, "the window kept the log's room")
    }

    /// The window shows the operation as it goes, its step, item, bar and size, and keeps its height when the first size
    /// line comes; the log takes the items as they come, one a line; the stop button is named for the tip and VoiceOver.
    func testTheWindowShowsTheOperationAsItGoes() throws {
        let progress = progress()
        let window = ProgressWindow.make(progress)
        window.present(.window)
        defer { window.dismiss() }
        let shown = try XCTUnwrap(window.window)
        let height = shown.contentLayoutRect.height
        progress.reached(done: 1_000, of: 4_000)
        progress.reached(item: "a.txt")
        Hosting.spin(0.1)
        progress.reached(item: "b.txt")
        Hosting.spin(0.1)
        XCTAssertEqual(shown.contentLayoutRect.height, height, "the window jumped as the operation went")
        let texts = Hosting.texts(in: shown)
        for text in [progress.title(loc), progress.status(loc), progress.detail(loc)] { XCTAssertTrue(texts.contains(text), text) }
        XCTAssertEqual(views(NSProgressIndicator.self, in: shown.contentView).first?.doubleValue, 0.25)
        let stop = try XCTUnwrap(Hosting.control(loc.t("progress_stop"), in: shown) as? NSButton, "VoiceOver reads no stop button")
        XCTAssertEqual(stop.toolTip, loc.t("progress_stop"))
        XCTAssertEqual(stop.imagePosition, .imageOnly, "the stop button draws its name over its image")
        let content = try XCTUnwrap(shown.contentView)
        let place = { (view: NSView) in content.convert(view.alignmentRect(forFrame: view.frame), from: view.superview) }
        let icon = try XCTUnwrap(views(NSImageView.self, in: content).first)
        XCTAssertEqual(place(icon).minX, 20, "the icon is not at the left margin")
        XCTAssertEqual(place(icon).maxY, content.bounds.height - 20, "the icon is not at the top margin")
        XCTAssertEqual(place(stop).maxX, content.bounds.width - 20, accuracy: 1, "the bar does not reach the right margin")
        let log = try XCTUnwrap(views(ItemLogView.self, in: shown.contentView).first)
        XCTAssertEqual((log.documentView as? NSTextView)?.string, "a.txt\nb.txt")
    }

    private func views<T: NSView>(_ type: T.Type, in root: NSView?) -> [T] {
        guard let root else { return [] }
        return root.subviews.flatMap { child in [child].compactMap { $0 as? T } + views(type, in: child) }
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
        create(archive, workspace.sources, SevenZipBridge.CreateOptions(format: "7z"))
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
        XCTAssertEqual(ProgressWindow.icon(for: workspace.path("to be made.7z")).size, NSSize(width: 32, height: 32),
                       "the window draws it at 32 pt, the size of a file's own icon")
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
    /// left its window behind, with the name of every file it worked on. The last references go with the completion
    /// MainLoop.later hands over and with the engine's own queue, so their release is waited for, not timed.
    func testAnOperationShowsItsArchiveAndLetsGoOfItsWindow() throws {
        setDebugAnswers()
        defer { clearDebugAnswers() }
        let workspace = try Workspace()
        let archive = workspace.path("kept.zip")
        create(archive, workspace.sources, SevenZipBridge.CreateOptions(format: "zip"))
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
        XCTAssertTrue(Hosting.released { window == nil && progress == nil })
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
            XCTAssertTrue(window?.model === shown, "the rar operation was not shown")
        }
        wait { ran }
        XCTAssertTrue(ran)
        XCTAssertTrue(Hosting.released { window == nil && progress == nil })
        XCTAssertNil(window, "the rar operation kept its window")
        XCTAssertNil(progress, "the rar operation kept what it showed")
    }
}
