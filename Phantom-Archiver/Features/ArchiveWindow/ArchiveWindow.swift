import AppKit
import Observation

/// @witness ArchiveWindowViewTests
/// @witness ArchiveWindowTests
/// @witness ArchiveWindowViewTests.testAClosedWindowLetsGo
@MainActor
@Observable
final class ArchiveWindow: HostedModel {
    typealias Host = Hosted<ArchiveWindow, ArchiveWindowView>

    let model: ArchiveWindowModel
    var showsPreview = false
    private(set) var previewWidth = ArchiveWindowView.panelWidth
    @ObservationIgnored let localization: LocalizationManager
    @ObservationIgnored let router: (any WindowRouter)?
    @ObservationIgnored private(set) var list: ArchiveOutlineController!
    @ObservationIgnored private(set) var host: Host?
    @ObservationIgnored var copy: String?
    @ObservationIgnored var opening: Set<ArchiveWindowModel.Origin> = []
    @ObservationIgnored var operations = 0

    var window: NSWindow? { host?.window }

    static let frameName = "ArchiveWindow"
    /// @witness UnseenWindowsTests.testAUserSeesTheWindows
    static var frameAutosaveName: String? { UnseenWindows.isOn ? nil : frameName }
    static let previewWidthKey = "ArchiveWindowPreviewWidth"
    static var previewWidthStore: UserDefaults? = UnseenWindows.isOn ? nil : Prefs.defaults

    /// @witness ArchiveWindowViewTests.testThePreviewTakesTheWidthItIsDraggedTo
    func resizePreview(to width: CGFloat) {
        let room = (window?.contentLayoutRect.width ?? .infinity) - ArchiveWindowView.listMinimum.width - 1
        let widths = ArchiveWindowView.previewWidths
        previewWidth = max(widths.lowerBound, min(width, widths.upperBound, room))
    }

    /// @witness ArchiveWindowViewTests.testThePreviewsWidthIsRememberedOutsideATestRun
    func keepPreviewWidth() {
        Self.previewWidthStore?.set(Double(previewWidth), forKey: Self.previewWidthKey)
    }

    init(model: ArchiveWindowModel? = nil, localization: LocalizationManager = loc, router: (any WindowRouter)? = nil) {
        self.model = model ?? ArchiveWindowModel()
        self.localization = localization
        self.router = router
        if let saved = Self.previewWidthStore?.object(forKey: Self.previewWidthKey) as? Double { previewWidth = saved }
        list = ArchiveOutlineController(archive: self)
        list.applyLanguage(localization)
    }

    /// @witness ArchiveWindowPlacementTests.testAWindowOpensAtTheFrameSavedAndAsLarge
    /// @witness ArchiveWindowPlacementTests.testAWindowWithNothingSavedOpensInTheMiddle
    static func make(savedFrame: NSWindow.PersistableFrameDescriptor? = nil, model: ArchiveWindowModel? = nil,
                     localization: LocalizationManager = loc, router: (any WindowRouter)? = nil) -> ArchiveWindow {
        let archive = ArchiveWindow(model: model, localization: localization, router: router)
        var spec = WindowSpec(chrome: .appKit(title: { [weak archive] _ in archive?.model.title ?? AppInfo.name }),
                              style: [.titled, .closable, .miniaturizable, .resizable],
                              sizing: .resizable(min: ArchiveWindowView.listMinimum, initial: NSSize(width: 900, height: 560)))
        spec.subtitle = { [weak archive] _ in archive?.model.subtitle ?? "" }
        spec.toolbar = .archiveWindow
        archive.host = Host(model: archive, spec: spec, localization: localization) { ArchiveWindowView(archive: $0) }
        archive.place(savedFrame: savedFrame)
        return archive
    }

    @ObservationIgnored private var cameToFront = 0
    private static var fronts = 0

    private func comeToFront() {
        Self.fronts += 1
        cameToFront = Self.fronts
    }

    func didBecomeMain() { comeToFront() }

    /// @witness ArchiveWindowPlacementTests.testANewWindowCascadesFromTheOneInFront
    /// @witness ArchiveWindowPlacementTests.testANewWindowCascadesFromTheOnePlacedLastWhateverTheWindowServersOrder
    /// @witness ArchiveWindowPlacementTests.testANewWindowCascadesFromTheOneMadeMainLast
    /// @witness ArchiveWindowPlacementTests.testANewWindowCascadesFromTheOneBeforeTheWindowClosed
    private func place(savedFrame: NSWindow.PersistableFrameDescriptor?) {
        guard let window else { return }
        let front = NSApp.windows.compactMap { ($0.windowController as? Host)?.model }
            .filter { $0 !== self && $0.window?.isVisible == true }
            .max { $0.cameToFront < $1.cameToFront }?.window
        let saved = savedFrame ?? Self.frameAutosaveName.flatMap { Prefs.defaults.string(forKey: "NSWindow Frame \($0)") }
        if let saved { window.setFrame(from: saved) } else { window.center() }
        if let name = Self.frameAutosaveName { window.setFrameAutosaveName(name) }
        if let front { window.setFrameTopLeftPoint(window.cascadeTopLeft(from: NSPoint(x: front.frame.minX, y: front.frame.maxY))) }
        comeToFront()
    }

    func show() { host?.showWindow(nil) }

    func close() { host?.close() }

    // MARK: The archive

    /// @witness UnseenWindowsTests.testTheArchivesATestOpensStayOutOfOpenRecent
    func open(_ path: String, from origin: ArchiveWindowModel.Origin? = nil) {
        model.open(path, from: origin)
        reload()
    }

    /// @witness ArchiveWindowTests.testAFailedOpenKeepsTheEmptyWindowTheUserHad
    /// @witness ArchiveWindowTests.testAFailedOpenLeavesNoWindowOfItsOwn
    /// @witness ArchiveWindowTests.testAnArchiveInsideOpensInAWindowOfItsOwn
    func reload() {
        guard model.reload(), let path = model.archivePath else { return }
        list.reload()
        guard model.origin == nil else { return }
        window?.representedURL = URL(fileURLWithPath: path)
        if !UnseenWindows.isOn { NSDocumentController.shared.noteNewRecentDocumentURL(URL(fileURLWithPath: path)) }
    }

    /// @witness ArchiveWindowTests.testAnArchiveInsideOpensInAWindowOfItsOwn
    func dropCopy() {
        if let copy { try? FileManager.default.removeItem(atPath: copy) }
        copy = nil
    }

    // MARK: HostedModel

    var handlesCommands: Bool { true }

    /// @witness ArchiveWindowCommandTests.testAnOperationUnderWayHoldsBackTheArchivesCommands
    func canPerform(_ command: Command) -> Bool {
        if operations > 0, Self.waitingForOperations.contains(command) { return false }
        return model.canPerform(command)
    }

    static let waitingForOperations: Set<Command> = [
        .extractHere, .extractToFolder, .extractTo, .extractSelectedHere, .extractSelectedTo, .testArchive, .closeArchive,
    ]

    /// @witness ArchiveWindowCommandTests.testTheMenuTestsTheArchiveAndShowsAndHidesThePreview
    func isOn(_ command: Command) -> Bool { command == .showPreview && showsPreview }

    func search(_ text: String) {
        list.reloadData(selecting: model.search(text.trimmingCharacters(in: .whitespaces)))
    }

    func didClose() {
        router?.closed(self)
        dropCopy()
        list.clearPreview()
        let closed = host
        host = nil
        MainLoop.later { withExtendedLifetime(closed) {} }
    }
}
