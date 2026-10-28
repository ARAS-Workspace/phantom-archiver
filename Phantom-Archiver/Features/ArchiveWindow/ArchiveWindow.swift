import AppKit
import Observation

/// An archive window as the app knows it: what it shows (ArchiveWindowModel), its list, an AppKit island
/// (ArchiveOutlineController), whether the info panel is open, and the commands of its menus, toolbar and list. Its
/// window is a Hosted one, which make(savedFrame:) builds and places; the window and this object hold each other until
/// the window has closed.
@MainActor
@Observable
final class ArchiveWindow: HostedModel {
    typealias Host = Hosted<ArchiveWindow, ArchiveWindowView>

    let model: ArchiveWindowModel
    /// Whether the info panel is open: closed when the window comes up, opened and closed by Info (⌘I)
    var showsInspector = false
    /// The language the window is drawn in
    @ObservationIgnored let localization: LocalizationManager
    @ObservationIgnored private(set) var list: ArchiveOutlineController!
    /// The window, until it has closed
    @ObservationIgnored private(set) var host: Host?

    var window: NSWindow? { host?.window }

    /// The name AppKit saves the archive windows' frame under, in the app's defaults.
    static let frameName = "ArchiveWindow"

    /// The window's content without its window, as the previews draw it; make(savedFrame:) gives it its window.
    init(model: ArchiveWindowModel? = nil, localization: LocalizationManager = loc) {
        self.model = model ?? ArchiveWindowModel()
        self.localization = localization
        list = ArchiveOutlineController(archive: self)
        list.applyLanguage(localization)
    }

    /// A window with nothing open in it yet. `savedFrame` is a frame as AppKit writes one, which a test gives in place
    /// of the one the user's windows saved.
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

    /// Whether `window` is an archive window's.
    static func isArchiveWindow(_ window: NSWindow) -> Bool { window.windowController is Host }

    /// When the window last came to the front through the app: placed, or made main after (`didBecomeMain`). A new
    /// window cascades from the archive window up with the latest, and not from the window server's order or main
    /// window, which differ between an app in front and one in the background: on CI, where the test host is the app
    /// in front, the first window stayed main and first in that order, and the third window came up on top of the
    /// second; on a Mac, where the test host is in the background, no window is main.
    @ObservationIgnored private var cameToFront = 0
    private static var fronts = 0

    private func comeToFront() {
        Self.fronts += 1
        cameToFront = Self.fronts
    }

    func didBecomeMain() { comeToFront() }

    /// Puts the window where the user's archive windows saved their frame, or in the middle when none is saved, and
    /// one step down and right of the archive window last in front when one is up. It takes the saved frame once it
    /// has its toolbar: given it before, the toolbar made the window taller every time it opened. A test run leaves the
    /// frame, columns and sort order the user's windows saved as they were (PHANTOM_ARCHIVER_DEBUG_UNSEEN).
    private func place(savedFrame: NSWindow.PersistableFrameDescriptor?) {
        guard let window else { return }
        let front = NSApp.windows.compactMap { ($0.windowController as? Host)?.model }
            .filter { $0 !== self && $0.window?.isVisible == true }
            .max { $0.cameToFront < $1.cameToFront }?.window
        let saved = savedFrame ?? (UnseenWindows.isOn ? nil : UserDefaults.standard.string(forKey: "NSWindow Frame \(Self.frameName)"))
        if let saved { window.setFrame(from: saved) } else { window.center() }
        // The first archive window up takes the name and saves its frame from then on
        if !UnseenWindows.isOn { window.setFrameAutosaveName(Self.frameName) }
        if let front { window.setFrameTopLeftPoint(window.cascadeTopLeft(from: NSPoint(x: front.frame.minX, y: front.frame.maxY))) }
        comeToFront()
    }

    func show() { host?.showWindow(nil) }

    func close() { host?.close() }

    // MARK: The archive

    func open(_ path: String) {
        model.open(path)
        reload()
    }

    /// Lists the archive again; one that does not open leaves the window as it was.
    func reload() {
        guard model.reload(), let path = model.archivePath else { return }
        window?.representedURL = URL(fileURLWithPath: path)
        list.reload()
        // A test run leaves the user's Open Recent as it was
        if !UnseenWindows.isOn { NSDocumentController.shared.noteNewRecentDocumentURL(URL(fileURLWithPath: path)) }
    }

    func applyFilter() {
        model.applyFilter()
        list.reloadData()
    }

    // MARK: HostedModel

    var handlesCommands: Bool { true }

    func canPerform(_ command: Command) -> Bool { model.canPerform(command) }

    func search(_ text: String) {
        model.filterText = text.trimmingCharacters(in: .whitespaces)
        applyFilter()
    }

    func didClose() {
        AppDelegate.shared.windowClosed(self)
        // The window and this object hold each other: let go of the window once its close has run
        let closed = host
        host = nil
        DispatchQueue.main.async { withExtendedLifetime(closed) {} }
    }
}
