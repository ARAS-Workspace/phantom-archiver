import XCTest
@testable import PhantomArchiver

/// Archive windows the way the user reaches them: what is dropped onto an open archive opens or goes to Create Archive,
/// never into it, and a file that does not open leaves the windows the user had. Drops go through handleDrop, as
/// AppKit's and SwiftUI's drops do, which does its work once the drop has returned: a window run modally inside the
/// drop took no clicks. An archive inside an archive opens in a window of its own, a file inside in its app. The app's
/// questions get the tests' debug answers, and what is extracted is not revealed in Finder (RevealAfterExtract NO in the
/// argument domain). Each test starts and ends with the host as it launched, one empty window. RAR archives are made
/// with RarTool when it is fetched.
@MainActor
final class ArchiveWindowTests: XCTestCase {
    private var workspace: Workspace!
    private var app: AppDelegate!
    private var rar: RarTool?
    private var savedArguments: [String: Any]?

    override func setUpWithError() throws {
        workspace = try Workspace()
        app = try XCTUnwrap(AppDelegate.shared)
        rar = try? RarTool.locate()
        let defaults = UserDefaults.standard
        let arguments = defaults.volatileDomain(forName: UserDefaults.argumentDomain)
        savedArguments = arguments
        defaults.removeVolatileDomain(forName: UserDefaults.argumentDomain)
        let added: [String: Any] = ["RevealAfterExtract": "NO"].merging(rar.map { ["RarPath": $0.url.path] } ?? [:]) { $1 }
        defaults.setVolatileDomain(arguments.merging(added) { $1 }, forName: UserDefaults.argumentDomain)
        setDebugAnswers()
        settle()
    }

    override func tearDown() {
        settle()
        clearDebugAnswers()
        if let savedArguments {
            UserDefaults.standard.removeVolatileDomain(forName: UserDefaults.argumentDomain)
            UserDefaults.standard.setVolatileDomain(savedArguments, forName: UserDefaults.argumentDomain)
        }
        savedArguments = nil
        workspace = nil
    }

    // MARK: Helpers

    /// Leaves the app's windows as the host launched with them: one empty window.
    /// Drops `urls` onto `window` and turns the run loop until the drop has done its work.
    private func drop(_ urls: [URL], onto window: ArchiveWindow) {
        window.handleDrop(urls)
        XCTAssertTrue(Hosting.drainLater(), "the drop's work did not run")
    }

    private func settle() {
        let empty = app.windows.first { $0.model.info == nil && $0.model.archivePath == nil } ?? app.showEmptyWindow()
        for controller in app.windows where controller !== empty { controller.close() }
        empty.show()
    }

    /// The formats the drops are tried on: 7z and ZIP through 7-Zip, RAR through rar when it is fetched.
    private var formats: [String] { ["7z", "zip"] + (rar == nil ? [] : ["rar"]) }

    /// An archive at `relative` holding `sources`, written by 7-Zip or, for .rar, by rar.
    private func makeArchive(_ relative: String, of sources: [String]? = nil) throws -> String {
        let archive = workspace.path(relative)
        let items = sources ?? workspace.sources
        if (relative as NSString).pathExtension == "rar" {
            let rar = try XCTUnwrap(rar)
            let made = try rar.run(RarRunner.addArguments + ["-ma5", "--", archive] + items, in: workspace.root.path)
            XCTAssertEqual(made.status, 0, made.output)
        } else {
            create(archive, items, SevenZipBridge.CreateOptions(format: (relative as NSString).pathExtension))
        }
        return archive
    }

    /// A window with `archive` open in it, outside the app's list of windows and routed through the app: a target to
    /// drop onto.
    private func window(showing archive: String) throws -> ArchiveWindow {
        let controller = ArchiveWindow.make(router: app)
        controller.show()
        controller.open(archive)
        XCTAssertNotNil(controller.model.info, "\(archive) did not open")
        addTeardownBlock { controller.close() }
        return controller
    }

    /// The names in an archive, composed (NFC) so that Turkish names compare as typed.
    private func names(in archive: String) -> Set<String> {
        guard case .ok(let info) = ArchiveReader.list(archive, password: nil) else { return [] }
        return Set(info.entries.map { $0.name.precomposedStringWithCanonicalMapping })
    }

    private func names(_ controller: ArchiveWindow) -> Set<String> {
        Set(controller.model.info?.entries.map { $0.name.precomposedStringWithCanonicalMapping } ?? [])
    }

    /// Runs the main loop until `condition` holds or `timeout` passes, and says whether it held.
    private func eventually(timeout: TimeInterval = 60, _ condition: () -> Bool) -> Bool {
        let end = Date(timeIntervalSinceNow: timeout)
        while !condition(), Date() < end { RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.05)) }
        return condition()
    }

    // MARK: The app

    /// A window reaches the app only through the router it was made with: the app's windows have the app's, and no code
    /// of a feature names AppDelegate. The archive window reached it through AppDelegate.shared in nine places, and
    /// About read its links from it.
    func testTheWindowReachesTheAppOnlyThroughItsRouter() throws {
        XCTAssertFalse(app.windows.isEmpty)
        XCTAssertTrue(app.windows.allSatisfy { $0.router === app }, "a window of the app's has another router")
        let folder = Repository.sources.appendingPathComponent("Features")
        let files = try XCTUnwrap(FileManager.default.enumerator(at: folder, includingPropertiesForKeys: nil))
        var found: [String] = []
        for case let url as URL in files where url.pathExtension == "swift" {
            let lines = try String(contentsOf: url, encoding: .utf8).components(separatedBy: "\n")
            for (index, line) in lines.enumerated()
            where !line.trimmingCharacters(in: .whitespaces).hasPrefix("//") && line.contains("AppDelegate") {
                found.append("\(url.lastPathComponent):\(index + 1)")
            }
        }
        XCTAssertEqual(found, [], "a feature names the app")
    }

    // MARK: Drops

    /// Onto an open archive, archives open in windows of their own and the other items bring up Create Archive with them,
    /// as a sheet on that window, which leaves the app's other windows to the mouse; the open archive stays as it was.
    /// They all went into it, and Create Archive was a window of its own that held the whole app until it closed.
    func testItemsDroppedOntoAnOpenArchiveOpenOrCreateArchives() throws {
        let extra = try makeArchive("extra.zip", of: [workspace.path("src/a.txt")])
        try Data("note\n".utf8).write(to: workspace.url("note.txt"))
        let target = try window(showing: try makeArchive("target.7z"))
        let before = names(target)
        try withEnvironment([.compress: "window"]) {
            drop([URL(fileURLWithPath: extra), workspace.url("note.txt")], onto: target)
            XCTAssertTrue(Hosting.eventually { target.window?.attachedSheet != nil }, "Create Archive is no sheet on the window")
            let sheet = try XCTUnwrap(target.window?.attachedSheet)
            let form = try XCTUnwrap(HostWindow.registered.compactMap { $0 as? HostedAppKit<CompressFormModel> }.first)
            XCTAssertTrue(form.window === sheet)
            XCTAssertTrue((form.model.path as NSString).lastPathComponent.hasPrefix("note."), form.model.path)
            XCTAssertNil(NSApp.modalWindow, "Create Archive held the whole app")
            XCTAssertTrue(Hosting.press(.escape, in: sheet))
            XCTAssertTrue(Hosting.eventually { target.window?.attachedSheet == nil }, "the sheet stayed")
        }
        XCTAssertTrue(app.windows.contains { $0.model.archivePath.map(AppDelegate.resolved) == AppDelegate.resolved(extra) },
                      "the dropped archive did not open")
        XCTAssertEqual(names(target), before)
        XCTAssertEqual(names(in: target.model.archivePath ?? ""), before)
    }

    /// Archives dropped on their own onto an open archive open in windows of their own, once the drop has returned;
    /// nothing is added.
    func testArchivesDroppedAloneOpenInTheirOwnWindows() throws {
        let target = try window(showing: try makeArchive("target.7z"))
        let other = try makeArchive("other.zip")
        let before = names(target)
        let opened = { self.app.windows.contains { $0.model.archivePath.map(AppDelegate.resolved) == AppDelegate.resolved(other) } }
        target.handleDrop([URL(fileURLWithPath: other)])
        XCTAssertFalse(opened(), "the archive opened before the drop returned")
        XCTAssertTrue(Hosting.drainLater(), "the drop's work did not run")
        XCTAssertTrue(opened(), "the dropped archive did not open")
        XCTAssertEqual(names(target), before)
        XCTAssertEqual(names(in: target.model.archivePath ?? ""), before)
    }

    // MARK: Archives inside archives

    /// A ZIP holding docs/inner.zip, an archive of the sources, beside docs/notes.txt, in a folder of its own: what is
    /// extracted beside it is found there.
    private func nestedArchive() throws -> (outer: String, inner: String) {
        _ = try workspace.makeDirectory("pack/docs")
        let inner = try makeArchive("pack/docs/inner.zip")
        try Data("notes\n".utf8).write(to: workspace.url("pack/docs/notes.txt"))
        _ = try workspace.makeDirectory("outer")
        let outer = workspace.path("outer/outer.zip")
        create(outer, [workspace.path("pack/docs")], SevenZipBridge.CreateOptions(format: "zip"))
        return (outer, inner)
    }

    /// The node at `path` in the archive `window` shows.
    private func node(_ path: String, in window: ArchiveWindow) throws -> Node {
        let folder = (path as NSString).deletingLastPathComponent
        let parent = try XCTUnwrap(folder.isEmpty ? window.model.root : window.model.node(at: folder), folder)
        return try XCTUnwrap(parent.children.first { $0.name == (path as NSString).lastPathComponent }, path)
    }

    /// The window the app opened for the archive `origin` leads to, once it has.
    private func nested(_ origin: ArchiveWindowModel.Origin) throws -> ArchiveWindow {
        XCTAssertTrue(eventually(timeout: 30) { self.app.windows.contains { $0.model.origin == origin } }, "no window for \(origin.inner)")
        return try XCTUnwrap(app.windows.first { $0.model.origin == origin })
    }

    /// An archive inside an archive opens in a window of its own from a temporary copy: titled with its name, its
    /// subtitle the archive on the disk and the folder inside, with no proxy icon. Opening it again brings that window
    /// forward, and closing the window removes the copy.
    func testAnArchiveInsideOpensInAWindowOfItsOwn() throws {
        let (outer, inner) = try nestedArchive()
        let target = try window(showing: outer)
        let item = try node("docs/inner.zip", in: target)
        target.openItem(item)
        let window = try nested(ArchiveWindowModel.Origin(outer: outer, inner: ["docs/inner.zip"]))
        XCTAssertEqual(names(window), names(in: inner))
        XCTAssertTrue(eventually(timeout: 5) { window.window?.title == "inner.zip" && window.window?.subtitle == "outer.zip › docs" },
                      "\(window.window?.title ?? "") \(window.window?.subtitle ?? "")")
        XCTAssertNil(window.window?.representedURL, "a temporary copy got a proxy icon")
        let copy = try XCTUnwrap(window.copy)
        XCTAssertTrue(FileManager.default.fileExists(atPath: (copy as NSString).appendingPathComponent("docs/inner.zip")))
        let count = app.windows.count
        target.openItem(item)
        XCTAssertEqual(OperationCenter.running, 0, "the archive was extracted again")
        XCTAssertEqual(app.windows.count, count, "the archive opened twice")
        window.close()
        XCTAssertTrue(eventually(timeout: 5) { !FileManager.default.fileExists(atPath: copy) }, "the copy stayed")
    }

    /// A file inside an archive that is no archive goes, from a temporary copy, to the app the system opens it with.
    func testAFileInsideGoesToItsApp() throws {
        let (outer, _) = try nestedArchive()
        let target = try window(showing: outer)
        let screen = UnseenScreen()
        try withPrompter(screen) {
            target.openItem(try node("docs/notes.txt", in: target))
            XCTAssertTrue(eventually(timeout: 30) { !screen.reached.isEmpty }, "nothing was opened")
        }
        guard case .open(let url) = try XCTUnwrap(screen.reached.first) else { return XCTFail("\(screen.reached)") }
        // The copy stays for the app until this one quits; the test removes its own
        addTeardownBlock { try? FileManager.default.removeItem(at: url.deletingLastPathComponent().deletingLastPathComponent()) }
        XCTAssertTrue(url.path.hasSuffix("/docs/notes.txt"), url.path)
        XCTAssertEqual(try String(contentsOf: url, encoding: .utf8), "notes\n")
        XCTAssertFalse(app.windows.contains { $0.model.origin != nil }, "a text file opened in a window")
    }

    /// In the window of an archive inside another, Extract Here and Extract to Folder put the files beside the archive
    /// on the disk, not in the temporary copy; closing the archive there removes the copy.
    func testANestedWindowExtractsBesideTheOuterArchive() throws {
        let (outer, _) = try nestedArchive()
        let target = try window(showing: outer)
        target.openItem(try node("docs/inner.zip", in: target))
        let window = try nested(ArchiveWindowModel.Origin(outer: outer, inner: ["docs/inner.zip"]))
        let copy = try XCTUnwrap(window.copy)
        window.perform(.extractHere)
        XCTAssertTrue(eventually(timeout: 30) { FileManager.default.fileExists(atPath: self.workspace.path("outer/a.txt")) },
                      "nothing came out beside the archive on the disk")
        window.perform(.extractToFolder)
        XCTAssertTrue(eventually(timeout: 30) { FileManager.default.fileExists(atPath: self.workspace.path("outer/inner/a.txt")) },
                      "no folder named after the archive beside the one on the disk")
        XCTAssertFalse(FileManager.default.fileExists(atPath: (copy as NSString).appendingPathComponent("docs/a.txt")))
        window.perform(.closeArchive)
        XCTAssertFalse(FileManager.default.fileExists(atPath: copy), "the copy stayed once the archive was closed")
        XCTAssertNil(window.model.origin)
    }

    /// A copy of an archive inside another that does not open leaves no window, and the copy goes.
    func testANestedArchiveThatDoesNotOpenLeavesNothing() throws {
        let copy = try workspace.makeDirectory("copy")
        try Data("not an archive".utf8).write(to: workspace.url("copy/bad.zip"))
        let origin = ArchiveWindowModel.Origin(outer: workspace.path("outer.zip"), inner: ["bad.zip"])
        let count = app.windows.count
        _ = printed { app.openNested(workspace.path("copy/bad.zip"), from: origin, copy: copy) }
        XCTAssertEqual(app.windows.count, count, "a window stayed for an archive that did not open")
        XCTAssertFalse(FileManager.default.fileExists(atPath: copy), "the copy stayed")
    }

    /// A volume of a set inside an archive opens the whole set, from its first volume, whichever volume is opened.
    func testAVolumeSetInsideOpensWhole() throws {
        _ = try workspace.makeDirectory("pack/set")
        let volumes = workspace.path("pack/set/x.7z")
        create(volumes, workspace.sources, SevenZipBridge.CreateOptions(format: "7z", volumeSize: 300_000))
        XCTAssertTrue(FileManager.default.fileExists(atPath: volumes + ".002"), "7-Zip wrote one volume")
        _ = try workspace.makeDirectory("outer")
        let outer = workspace.path("outer/volumes.zip")
        create(outer, [workspace.path("pack/set")], SevenZipBridge.CreateOptions(format: "zip"))
        let target = try window(showing: outer)
        target.openItem(try node("set/x.7z.002", in: target))
        let window = try nested(ArchiveWindowModel.Origin(outer: outer, inner: ["set/x.7z.001"]))
        XCTAssertEqual(names(window), names(in: volumes + ".001"))
    }

    /// An archive inside opens once however often it is asked for before its copy is ready: the volumes of a set
    /// selected and opened together, or the same item opened twice in a row, as a second double-click before the
    /// progress shows does. Each asked for an extraction of its own and opened a window of its own.
    func testAnArchiveInsideAskedForTwiceOpensOnce() throws {
        _ = try workspace.makeDirectory("pack/set")
        create(workspace.path("pack/set/x.7z"), workspace.sources, SevenZipBridge.CreateOptions(format: "7z", volumeSize: 300_000))
        _ = try workspace.makeDirectory("outer")
        let volumes = workspace.path("outer/volumes.zip")
        create(volumes, [workspace.path("pack/set")], SevenZipBridge.CreateOptions(format: "zip"))
        let (outer, _) = try nestedArchive()
        let temporary = FileManager.default.temporaryDirectory.path
        let copies = { Set((try? FileManager.default.contentsOfDirectory(atPath: temporary)) ?? []).filter { $0.hasPrefix("open-") } }

        let set = try window(showing: volumes)
        var before = copies()
        set.model.selection = [try node("set/x.7z.001", in: set), try node("set/x.7z.002", in: set)]
        set.openSelected()
        let whole = ArchiveWindowModel.Origin(outer: volumes, inner: ["set/x.7z.001"])
        _ = try nested(whole)
        XCTAssertTrue(eventually(timeout: 30) { OperationCenter.running == 0 })
        XCTAssertEqual(app.windows.filter { $0.model.origin == whole }.count, 1, "the set opened in two windows")
        XCTAssertEqual(copies().subtracting(before).count, 1, "the set was extracted twice")

        let target = try window(showing: outer)
        before = copies()
        let item = try node("docs/inner.zip", in: target)
        target.openItem(item)
        target.openItem(item)
        let inner = ArchiveWindowModel.Origin(outer: outer, inner: ["docs/inner.zip"])
        _ = try nested(inner)
        XCTAssertTrue(eventually(timeout: 30) { OperationCenter.running == 0 })
        XCTAssertEqual(app.windows.filter { $0.model.origin == inner }.count, 1, "the archive opened in two windows")
        XCTAssertEqual(copies().subtracting(before).count, 1, "the archive was extracted twice")

        // Once its window has closed, or its copy could not be made, the item opens again
        app.windows.first { $0.model.origin == inner }?.close()
        let away = workspace.path("outer/outer.zip.away")
        try FileManager.default.moveItem(atPath: outer, toPath: away)
        let told = printed {
            target.openItem(item)
            XCTAssertTrue(eventually(timeout: 30) { OperationCenter.running == 0 })
        }
        XCTAssertTrue(told.contains(loc.t("extract_failed_title")), told)
        XCTAssertFalse(told.contains(loc.t("open_failed_title")), "a copy that was not made was opened: \(told)")
        try FileManager.default.moveItem(atPath: away, toPath: outer)
        target.openItem(item)
        _ = try nested(inner)
    }

    // MARK: Volume sets

    /// A split archive rar writes (vol.part1.rar …) and the same volumes copied under old-style names (old.rar, old.r00
    /// …), which 7-Zip reads the same; rar 7 no longer writes those itself.
    private func makeVolumeSets() throws -> (new: [String], old: [String]) {
        guard let rar else { throw XCTSkip("RARLAB's rar is not fetched; run External/fetch-rar.sh") }
        let made = try rar.run(RarRunner.addArguments + ["-ma5", "-v300k", "--", workspace.path("vol.rar")] + workspace.sources,
                               in: workspace.root.path)
        XCTAssertEqual(made.status, 0, made.output)
        let parts = try FileManager.default.contentsOfDirectory(atPath: workspace.root.path).filter { $0.hasPrefix("vol.part") }.sorted()
        XCTAssertGreaterThan(parts.count, 2, "\(parts)")
        var old: [String] = []
        for (index, part) in parts.enumerated() {
            let piece = workspace.path(index == 0 ? "old.rar" : String(format: "old.r%02d", index - 1))
            try FileManager.default.copyItem(atPath: workspace.path(part), toPath: piece)
            old.append(piece)
        }
        return (parts.map(workspace.path), old)
    }

    /// The archives the app's windows show, by name.
    private var shown: [String] { app.windows.compactMap { $0.model.archivePath.map { ($0 as NSString).lastPathComponent } }.sorted() }

    /// Upstream 1.4.3 (533ce7e) brought a set down to its first volume only for the extracting and testing Quick
    /// Actions. Opened from Finder or through the Open Quick Action, dropped onto the empty window, or chosen in the
    /// window's Open panel, every volume opened in a window of its own, a later one showing only the items that start
    /// in it; the set now opens once.
    func testOpeningAVolumeSetOpensItOnce() throws {
        let sets = try makeVolumeSets()
        app.handleOpen(sets.old)
        XCTAssertEqual(shown, ["old.rar"], "an old-style set")
        settle()
        app.handleOpen([sets.new[1]])
        XCTAssertEqual(shown, ["vol.part1.rar"], "a later volume, the first beside it")
        settle()
        let empty = try XCTUnwrap(app.windows.first)
        drop(sets.old.dropFirst().map { URL(fileURLWithPath: $0) }, onto: empty)
        XCTAssertEqual(shown, ["old.rar"], "later volumes dropped onto the empty window")
        XCTAssertNotNil(app.windows.first?.model.info)
        settle()
        let window = try XCTUnwrap(app.windows.first)
        withEnvironment([.choose: sets.new[1]]) { _ = printed { window.perform(.openArchive) } }
        XCTAssertEqual(shown, ["vol.part1.rar"], "a later volume chosen in the Open panel")
        XCTAssertTrue(window.model.info != nil, "the set did not open in the empty window")
    }

    /// A file whose type is an archive (it conforms to public.archive, which the app claims in Finder) opens as one
    /// though its extension is not on the app's list, and a file on the list opens whatever its type: a tar named .gtar
    /// and a zip named .ipa open in windows, and an Apple Archive the engine cannot read is said not to open; a folder
    /// is a folder whatever its name. The .gtar and the Apple Archive went to Create Archive as items to pack.
    func testAnArchiveOfATypeOffTheListIsOpened() throws {
        create(workspace.path("backup.tar"), workspace.sources, SevenZipBridge.CreateOptions(format: "tar"))
        let gtar = workspace.path("backup.gtar")
        try FileManager.default.moveItem(atPath: workspace.path("backup.tar"), toPath: gtar)
        let aar = workspace.path("Backup.aar")
        try Data(repeating: 0x41, count: 4096).write(to: URL(fileURLWithPath: aar))
        let offer = "\(loc.t("compress_title")): "
        var told = printed { app.handleOpen([gtar]) }
        XCTAssertEqual(shown, ["backup.gtar"])
        settle()
        create(workspace.path("app.ipa"), workspace.sources, SevenZipBridge.CreateOptions(format: "zip"))
        told += printed { app.handleOpen([workspace.path("app.ipa")]) }
        XCTAssertEqual(shown, ["app.ipa"], "an extension on the list whose type is no archive")
        settle()
        let refused = printed { app.handleOpen([aar]) }
        XCTAssertTrue(refused.contains(loc.t("open_failed_title")), refused)
        XCTAssertFalse((told + refused).contains(offer), "Create Archive was offered for an archive: \(told + refused)")
        XCTAssertFalse(AppDelegate.isArchive(try workspace.makeDirectory("kit.aar")), "a folder named as an archive")
    }

    /// An archive dropped onto an empty window, or chosen in its Open panel, opens in that window, not in another empty
    /// one the app has.
    func testAnArchiveDroppedOntoAnEmptyWindowOpensInIt() throws {
        let first = try XCTUnwrap(app.windows.first)
        let second = app.showEmptyWindow()
        let archive = try makeArchive("dropped.zip")
        drop([URL(fileURLWithPath: archive)], onto: second)
        XCTAssertEqual(second.model.archivePath.map(AppDelegate.resolved), AppDelegate.resolved(archive))
        XCTAssertNil(first.model.info, "the archive opened in the other empty window")

        settle()
        let empty = try XCTUnwrap(app.windows.first)
        let other = app.showEmptyWindow()
        let chosen = try makeArchive("chosen.zip")
        withEnvironment([.choose: chosen]) { _ = printed { other.perform(.openArchive) } }
        XCTAssertEqual(other.model.archivePath.map(AppDelegate.resolved), AppDelegate.resolved(chosen))
        XCTAssertNil(empty.model.info, "the chosen archive opened in the other empty window")
    }

    // MARK: No archive window

    /// With no archive window in front (Settings, About or Licences alone), the app runs Open Archive… and New
    /// Archive… itself: the archive chosen in the panel opens in the empty window and Create Archive comes up for the
    /// items chosen, and a click on the Dock icon brings an empty window when no archive window is left. Both commands
    /// were disabled, and the Dock click opened nothing while Settings was up.
    func testWithNoArchiveWindowTheAppOpensAndCreatesArchives() throws {
        let archive = try makeArchive("chosen.zip")
        withEnvironment([.choose: archive]) { _ = printed { app.perform(.openArchive) } }
        XCTAssertEqual(shown, ["chosen.zip"])
        settle()

        var asked = ""
        withEnvironment([.choose: workspace.path("src/a.txt")]) { asked = printed { app.perform(.newArchive) } }
        XCTAssertTrue(asked.contains("\(loc.t("compress_title")): \(workspace.path("src/a."))"), asked)

        // The Dock click: an empty window while no window shows, as before, and now while no archive window is left
        let count = app.windows.count
        XCTAssertTrue(app.applicationShouldHandleReopen(NSApp, hasVisibleWindows: false))
        XCTAssertEqual(app.windows.count, count + 1)
        app.windows.last?.close()
        let kept = app.windows
        app.windows = []
        defer {
            for extra in app.windows { extra.close() }
            app.windows = kept
        }
        XCTAssertTrue(app.applicationShouldHandleReopen(NSApp, hasVisibleWindows: true))
        XCTAssertEqual(app.windows.count, 1, "the Dock click brought no window")
        XCTAssertNil(app.windows.first?.model.info)
    }

    // MARK: Failed opens

    /// A file that does not open, from Finder, dropped onto the empty window or locked with a password the user does
    /// not give, leaves the empty window the user had. Upstream 1.4.3 (533ce7e) found the window closed whenever
    /// another one was open.
    func testAFailedOpenKeepsTheEmptyWindowTheUserHad() throws {
        let broken = workspace.path("broken.rar")
        try Data(repeating: 0x41, count: 4096).write(to: URL(fileURLWithPath: broken))
        var locked = SevenZipBridge.CreateOptions(format: "7z", password: "pw")
        locked.encryptHeaders = true
        create(workspace.path("locked.7z"), workspace.sources, locked)
        let shown = ArchiveWindow.make(router: app)
        app.windows.append(shown)
        shown.show()
        shown.open(try makeArchive("shown.zip"))

        let attempts: [(String, (ArchiveWindow) -> Void)] = [
            ("opened from Finder", { _ in self.app.openArchive(broken, reuse: nil) }),
            ("dropped onto the empty window", { self.drop([URL(fileURLWithPath: broken)], onto: $0) }),
            ("password not given", { _ in self.app.openArchive(self.workspace.path("locked.7z"), reuse: nil) }),
        ]
        for (attempt, open) in attempts {
            let empty = app.windows.first { $0.model.info == nil && $0.model.archivePath == nil } ?? app.showEmptyWindow()
            open(empty)
            XCTAssertTrue(app.windows.contains { $0 === empty } && empty.window?.isVisible == true, attempt)
            XCTAssertTrue(app.windows.contains { $0 === shown } && shown.model.info != nil, "\(attempt): the archive window changed")
        }
    }

    /// The window a file that does not open was given closes again, and none is left behind empty.
    func testAFailedOpenLeavesNoWindowOfItsOwn() throws {
        let broken = workspace.path("broken.rar")
        try Data(repeating: 0x41, count: 4096).write(to: URL(fileURLWithPath: broken))

        // Only archive windows: the one opened for the broken file goes again
        let only = try XCTUnwrap(app.windows.first)
        only.open(try makeArchive("shown.zip"))
        XCTAssertNotNil(only.model.info)
        app.openArchive(broken, reuse: nil)
        XCTAssertEqual(app.windows.count, 1)
        XCTAssertTrue(app.windows.allSatisfy { $0.model.info != nil })

        // Only the empty window: it stays
        settle()
        app.openArchive(broken, reuse: nil)
        XCTAssertEqual(app.windows.count, 1)
        XCTAssertNil(app.windows.first?.model.info)
        XCTAssertEqual(app.windows.first?.window?.isVisible, true)
    }

    /// A file that does not open as the app starts leaves the app its window: the one made for the file is the only
    /// window, and closing it would quit the app. A second copy opens the file and, with PHANTOM_ARCHIVER_SNAPSHOT,
    /// saves its visible windows and quits.
    func testAFileThatDoesNotOpenAtLaunchLeavesAWindow() throws {
        let broken = workspace.path("broken.rar")
        try Data(repeating: 0x41, count: 4096).write(to: URL(fileURLWithPath: broken))
        let exit = try launchApp([broken], environment: [
            .snapshot: workspace.path("shot"), .snapshotDelay: "2",
        ])
        XCTAssertEqual(exit.status, 0, exit.output)
        XCTAssertTrue(workspace.exists("shot-0.png"), "the copy had no window left: \(exit.output)")
    }
}
