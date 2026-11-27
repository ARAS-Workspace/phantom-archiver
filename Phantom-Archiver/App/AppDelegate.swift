import AppKit
import UniformTypeIdentifiers

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate, WindowRouter {

    static var shared: AppDelegate!

    var windows: [ArchiveWindow] = []
    var pendingCommand: LaunchCommand?
    var pendingFiles: [String] = []
    private var launched = false
    var headless: Bool { pendingCommand != nil }
    private(set) lazy var menuBar = MenuBar(loc: loc, app: NSApp, appTarget: self, recent: self)

    /// @witness ArchiveWindowTests.testAnArchiveOfATypeOffTheListIsOpened
    static func isArchive(_ path: String) -> Bool {
        if Formats.isArchive(path) { return true }
        let type = try? URL(fileURLWithPath: path).resourceValues(forKeys: [.contentTypeKey]).contentType
        return type?.conforms(to: .archive) == true
    }

    // MARK: Lifecycle

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        menuBar.install()
        MainActor.assumeIsolated { DockProgress.start() }
        NotificationCenter.default.addObserver(
            self, selector: #selector(languageDidChange), name: LocalizationManager.didChange, object: loc)
        launched = true
        sweepTemporaryCopies()
        scheduleDebugSnapshot()
        if let cmd = pendingCommand {
            Dialogs.activate()
            runCommand(cmd)
            return
        }
        let files = pendingFiles
        pendingFiles = []
        if files.isEmpty {
            if windows.isEmpty { showEmptyWindow() }
        } else {
            handleOpen(files)
        }
        Dialogs.activate()
        settleWindowedLaunch()
    }

    /// @witness TempDirsTests.testALaunchSweepsTheFolderItIsGiven
    private func sweepTemporaryCopies() {
        guard let folder = UnseenWindows.isOn ? DebugVariable.sweep.value() : NSTemporaryDirectory() else { return }
        DispatchQueue.global(qos: .utility).async { TempDirs.sweep(in: folder) }
    }

    private func settleWindowedLaunch() {
        let stamp = QuickActions.stamp(bundlePath: Bundle.main.bundlePath, info: Bundle.main.infoDictionary ?? [:])
        if Prefs.defaults.string(forKey: "QuickActionsInstalledFor") != stamp, QuickActions.ownedByThisCopy {
            QuickActions.installAll()
            Prefs.defaults.set(stamp, forKey: "QuickActionsInstalledFor")
        }
        MainLoop.after(3) { if Prefs.checkUpdates { UpdateChecker.checkAutomatically() } }
        if QuickActions.ownedByThisCopy {
            askAssociationsWhenIdle()
        }
        warnAboutPlacementWhenIdle()
    }

    /// @witness LaunchQuestionsTests.testTheAssociationsQuestionWaitsForAnOpenSheet
    func askAssociationsWhenIdle() {
        MainLoop.after(0.8) {
            Dialogs.whenIdle { Associations.promptIfFirstLaunch() }
        }
    }

    @objc func showAssociations(_ sender: Any?) { Associations.show() }

    @objc func checkForUpdates(_ sender: Any?) {
        UpdateChecker.check(manual: true)
    }

    /// @witness OpenFilesTests
    func application(_ sender: NSApplication, openFiles filenames: [String]) {
        sender.reply(toOpenOrPrint: .success)
        if launched {
            scheduleOpen(filenames)
        } else {
            pendingFiles += filenames
        }
    }

    private var queuedFiles: [String] = []
    private func scheduleOpen(_ files: [String]) {
        queuedFiles += files
        MainLoop.after(0.2) { [weak self] in self?.flushQueuedFiles() }
    }
    private func flushQueuedFiles() {
        guard !queuedFiles.isEmpty else { return }
        if NSApp.modalWindow != nil {
            MainLoop.after(0.5) { [weak self] in self?.flushQueuedFiles() }
            return
        }
        let files = queuedFiles
        queuedFiles = []
        handleOpen(files)
    }

    /// @witness QuitTests.testOnlyAUsersCopyQuitsWithItsLastWindow
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { !headless && !UnseenWindows.isOn }

    var replyToTermination: (Bool) -> Void = { NSApp.reply(toApplicationShouldTerminate: $0) }

    /// @witness QuitTests
    /// @witness LargeFileTests.testQuittingStopsACompressionFirst
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard OperationCenter.running > 0 else { return .terminateNow }
        guard Dialogs.confirm(.key("quit_running_title"), .key("quit_running_message", OperationCenter.running),
                              okTitle: .key("quit_stop_and_quit")) else { return .terminateCancel }
        OperationCenter.cancelAll()
        OperationCenter.afterAll { [weak self] in self?.replyToTermination(true) }
        return .terminateLater
    }

    func applicationWillTerminate(_ notification: Notification) { TempDirs.cleanupAll() }

    @objc func showSettings(_ sender: Any?) { MainActor.assumeIsolated { SettingsWindow.show() } }

    /// @witness ArchiveWindowTests.testWithNoArchiveWindowTheAppOpensAndCreatesArchives
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag || windows.isEmpty, !headless { showEmptyWindow() }
        return true
    }

    // MARK: Windows

    @discardableResult
    func showEmptyWindow() -> ArchiveWindow {
        let archive = MainActor.assumeIsolated {
            let archive = ArchiveWindow.make(router: self)
            archive.show()
            return archive
        }
        windows.append(archive)
        return archive
    }

    func closed(_ archive: ArchiveWindow) {
        windows.removeAll { $0 === archive }
    }

    /// @witness ArchiveWindowTests.testAnArchiveInsideOpensInAWindowOfItsOwn
    func window(for origin: ArchiveWindowModel.Origin) -> ArchiveWindow? {
        MainActor.assumeIsolated { windows.first { $0.model.origin == origin } }
    }

    static func resolved(_ path: String) -> String {
        URL(fileURLWithPath: path).standardizedFileURL.resolvingSymlinksInPath().path
    }

    /// @witness ArchiveWindowTests.testOpeningAVolumeSetOpensItOnce
    /// @witness ArchiveWindowTests.testAFileThatDoesNotOpenAtLaunchLeavesAWindow
    func handleOpen(_ rawFiles: [String]) {
        openOrCreate(rawFiles, reuse: nil, host: nil)
    }

    /// @witness OpenFilesTests.testFinderAndADropTakeItemsByOneRule
    func openOrCreate(_ paths: [String], reuse: ArchiveWindow?, host: NSWindow?) {
        var seen = Set<String>()
        let files = VolumeSets.firstVolumes(paths.filter { seen.insert(Self.resolved($0)).inserted })
        for archive in files where Self.isArchive(archive) { openArchive(archive, reuse: reuse) }
        let others = files.filter { !Self.isArchive($0) }
        guard !others.isEmpty else { return }
        compressWithDialog(items: others, host: host) { [weak self, weak reuse] path in
            if let path {
                self?.openArchive(path, reuse: reuse)
            } else if self?.windows.isEmpty == true {
                self?.showEmptyWindow()
            }
        }
    }

    func openArchive(_ path: String, reuse: ArchiveWindow?) {
        MainActor.assumeIsolated {
            let path = Self.resolved(path)
            if let existing = windows.first(where: { $0.model.archivePath.map(Self.resolved) == path }) {
                existing.window?.makeKeyAndOrderFront(nil)
                return
            }
            let archive: ArchiveWindow
            var created = false
            if let reuse, reuse.model.info == nil {
                archive = reuse
            } else if let empty = windows.first(where: { $0.model.info == nil && $0.model.archivePath == nil }) {
                archive = empty
            } else {
                archive = ArchiveWindow.make(router: self)
                windows.append(archive)
                created = true
            }
            archive.show()
            archive.window?.makeKeyAndOrderFront(nil)
            archive.open(path)
            if archive.model.info == nil, created, windows.count > 1 { archive.close() }
        }
    }

    /// @witness ArchiveWindowTests.testOpeningAVolumeSetOpensItOnce
    /// @witness ArchiveWindowTests.testWithNoArchiveWindowTheAppOpensAndCreatesArchives
    func openChosen(reuse: ArchiveWindow?) {
        let files = Dialogs.chooseFiles(title: loc.t("panel_open_archive_title"), prompt: loc.t("open"), archivesOnly: true)
        for f in VolumeSets.firstVolumes(files) { openArchive(f, reuse: reuse) }
    }

    /// @witness ArchiveWindowTests.testWithNoArchiveWindowTheAppOpensAndCreatesArchives
    func compressChosen(host: NSWindow?, reuse: ArchiveWindow?) {
        let items = Dialogs.chooseFiles(title: loc.t("panel_compress_message"), prompt: loc.t("choose"), archivesOnly: false)
        guard !items.isEmpty else { return }
        compressWithDialog(items: items, host: host) { [weak self, weak reuse] path in
            if let path { self?.openArchive(path, reuse: reuse) }
        }
    }

    /// @witness ArchiveWindowTests.testAnArchiveInsideOpensInAWindowOfItsOwn
    func openNested(_ path: String, from origin: ArchiveWindowModel.Origin, copy: String) {
        MainActor.assumeIsolated {
            let archive = ArchiveWindow.make(router: self)
            windows.append(archive)
            archive.copy = copy
            archive.show()
            archive.window?.makeKeyAndOrderFront(nil)
            archive.open(path, from: origin)
            if archive.model.info == nil { archive.close() }
        }
    }

    /// @witness CommandLineModeTests.testTheCompressDialogWaitsForTheUser
    func compressWithDialog(items: [String], host: NSWindow?, completion: @escaping (String?) -> Void) {
        let opts = CompressOptions.withDefaults(for: items)
        let form = MainActor.assumeIsolated { CompressFormModel(options: opts, itemCount: items.count) }
        Dialogs.createArchive(form, on: host) { chosen in
            guard let chosen else { completion(nil); return }
            self.compress(items, options: chosen, host: host) { ok, path in completion(ok ? path : nil) }
        }
    }

    /// @witness CommandLineModeTests
    func compress(_ items: [String], options: CompressOptions, host: NSWindow?, then done: @escaping (Bool, String) -> Void) {
        Ops.compress(items: items, options: options, host: host) { ok, path in
            if ok, Prefs.revealAfterCompress { Ops.revealInFinder(path) }
            done(ok, path)
        }
    }
}
