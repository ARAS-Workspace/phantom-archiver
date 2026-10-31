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
    var showsInspector = false
    @ObservationIgnored let localization: LocalizationManager
    @ObservationIgnored private(set) var list: ArchiveOutlineController!
    @ObservationIgnored private(set) var columns: ArchiveColumnsController!
    @ObservationIgnored private(set) var host: Host?
    @ObservationIgnored var copy: String?

    var window: NSWindow? { host?.window }

    static let frameName = "ArchiveWindow"
    static let viewModeKey = "ArchiveWindowViewMode"
    static var viewModeStore: UserDefaults? = UnseenWindows.isOn ? nil : .standard

    init(model: ArchiveWindowModel? = nil, localization: LocalizationManager = loc) {
        self.model = model ?? ArchiveWindowModel()
        self.localization = localization
        list = ArchiveOutlineController(archive: self)
        list.applyLanguage(localization)
        columns = ArchiveColumnsController(archive: self)
        if let saved = Self.viewModeStore?.string(forKey: Self.viewModeKey).flatMap(ArchiveWindowModel.ViewMode.init) {
            self.model.viewMode = saved
        }
    }

    /// @witness ArchiveWindowPlacementTests.testAWindowOpensAtTheFrameSavedAndAsLarge
    /// @witness ArchiveWindowPlacementTests.testAWindowWithNothingSavedOpensInTheMiddle
    static func make(savedFrame: NSWindow.PersistableFrameDescriptor? = nil, model: ArchiveWindowModel? = nil,
                     localization: LocalizationManager = loc) -> ArchiveWindow {
        let archive = ArchiveWindow(model: model, localization: localization)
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
        let saved = savedFrame ?? (UnseenWindows.isOn ? nil : UserDefaults.standard.string(forKey: "NSWindow Frame \(Self.frameName)"))
        if let saved { window.setFrame(from: saved) } else { window.center() }
        if !UnseenWindows.isOn { window.setFrameAutosaveName(Self.frameName) }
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
        columns.reload()
        guard model.origin == nil else { return }
        window?.representedURL = URL(fileURLWithPath: path)
        if !UnseenWindows.isOn { NSDocumentController.shared.noteNewRecentDocumentURL(URL(fileURLWithPath: path)) }
    }

    /// @witness ArchiveWindowTests.testAnArchiveInsideOpensInAWindowOfItsOwn
    func dropCopy() {
        if let copy { try? FileManager.default.removeItem(atPath: copy) }
        copy = nil
    }

    /// @witness ArchiveWindowColumnsTests.testASearchShowsTheListAndEndingItBringsBackTheColumns
    func applyFilter() {
        model.applyFilter()
        list.reloadData()
        if model.showsColumns { columns.reload() }
    }

    /// @witness ArchiveWindowColumnsTests.testTheViewChosenIsRememberedOutsideATestRun
    func show(_ mode: ArchiveWindowModel.ViewMode) {
        model.viewMode = mode
        Self.viewModeStore?.set(mode.rawValue, forKey: Self.viewModeKey)
        if model.showsColumns { columns.reload() } else { list.syncSelection() }
    }

    // MARK: HostedModel

    var handlesCommands: Bool { true }

    func canPerform(_ command: Command) -> Bool { model.canPerform(command) }

    func isOn(_ command: Command) -> Bool { model.isOn(command) }

    func search(_ text: String) {
        model.filterText = text.trimmingCharacters(in: .whitespaces)
        applyFilter()
    }

    func didClose() {
        AppDelegate.shared.windowClosed(self)
        dropCopy()
        let closed = host
        host = nil
        DispatchQueue.main.async { withExtendedLifetime(closed) {} }
    }
}
