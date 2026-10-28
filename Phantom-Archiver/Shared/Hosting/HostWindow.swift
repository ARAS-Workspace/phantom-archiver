import AppKit
import SwiftUI

/// The one bridge between an AppKit window and SwiftUI content. The window is made first and given its content after,
/// since a window given its content at creation loses the first title SwiftUI bridges into it. It applies
/// PHANTOM_ARCHIVER_DEBUG_UNSEEN, is registered while it is open, and lets go of its model once it has closed. Menu
/// items reach the model through performCommand(_:), by the CommandResponder extension the archive window uses; a
/// window whose model takes no commands does not answer performCommand: at all, so they go on to the window behind it.
@MainActor
class HostWindow: NSWindowController, NSWindowDelegate, NSMenuItemValidation, NSToolbarItemValidation, @MainActor CommandResponder {
    /// The hosted windows open now.
    private(set) static var registered: [HostWindow] = []
    /// How many times the window has come up, for the tests of a delayed presentation.
    private(set) var presentations = 0
    /// What the chrome bridges from SwiftUI: nothing when AppKit gives the title.
    private(set) var bridging: NSHostingSceneBridgingOptions = []
    private let target: any HostedModel
    private let localization: LocalizationManager
    private let title: (@MainActor (LocalizationManager) -> String)?
    private let subtitle: (@MainActor (LocalizationManager) -> String)?
    private var toolbarBuilder: ToolbarBuilder?
    private var pending: DispatchWorkItem?
    private var modalOutcome: Any?
    private var isModal = false

    fileprivate init(target: any HostedModel, spec: WindowSpec, localization: LocalizationManager, content: NSViewController) {
        self.target = target
        self.localization = localization
        if case .appKit(let title) = spec.chrome { self.title = title } else { title = nil }
        subtitle = spec.subtitle
        var initial = NSSize(width: 100, height: 100)
        if case .resizable(_, let size) = spec.sizing { initial = size }
        let window = NSWindow(contentRect: CGRect(origin: .zero, size: initial), styleMask: spec.style, backing: .buffered,
                              defer: false)
        window.isReleasedWhenClosed = false
        UnseenWindows.apply(to: window)
        super.init(window: window)
        window.delegate = self
        switch spec.chrome {
        case .appKit:
            followChrome()
            NotificationCenter.default.addObserver(
                self, selector: #selector(languageDidChange), name: LocalizationManager.didChange, object: localization)
            if let toolbar = spec.toolbar {
                let builder = ToolbarBuilder(spec: toolbar, localization: localization,
                                             search: { [weak self] in self?.target.search($0) },
                                             validate: { [weak self] in self?.validateToolbarItem($0) ?? false })
                toolbarBuilder = builder
                window.toolbar = builder.toolbar()
                window.toolbarStyle = toolbar.style
            }
        case .bridged(let options):
            bridging = options
        }
        // A resizable window keeps its size when it takes its content: given the content's own, still empty, it shrank
        // for a moment and squeezed the toolbar's title, which AppKit logged as conflicting constraints
        if case .resizable = spec.sizing { content.view.setFrameSize(initial) }
        window.contentViewController = content
        if case .resizable(let min, let size) = spec.sizing {
            window.contentMinSize = min
            window.setContentSize(size)
        }
    }

    required init?(coder: NSCoder) { fatalError("HostWindow is made in code") }

    /// Empties the toolbar's search field without sending its action: the model has let go of what it held.
    func clearSearch() {
        for case let search as NSSearchToolbarItem in window?.toolbar?.items ?? [] { search.searchField.stringValue = "" }
    }

    @objc private func languageDidChange() {
        if let title { window?.title = title(localization) }
        if let toolbar = window?.toolbar { toolbarBuilder?.relabel(toolbar) }
    }

    /// Sets the title and subtitle, and again whenever what they read changes: the model's state, as an archive opening,
    /// or the language.
    private func followChrome() {
        guard title != nil || subtitle != nil else { return }
        withObservationTracking {
            if let title { window?.title = title(localization) }
            if let subtitle { window?.subtitle = subtitle(localization) }
        } onChange: { [weak self] in
            DispatchQueue.main.async { MainActor.assumeIsolated { self?.followChrome() } }
        }
    }

    // MARK: Commands

    override func responds(to selector: Selector!) -> Bool {
        selector == .performCommand ? target.handlesCommands : super.responds(to: selector)
    }

    @objc func performCommand(_ sender: Any?) { performCommand(from: sender) }

    func validateMenuItem(_ item: NSMenuItem) -> Bool { canPerformCommand(of: item) }

    func validateToolbarItem(_ item: NSToolbarItem) -> Bool { canPerformCommand(of: item) }

    func canPerform(_ command: Command) -> Bool { target.canPerform(command) }

    func perform(_ command: Command) { target.perform(command) }

    // MARK: Presenting

    func present(_ presentation: Presentation) {
        guard let window else { return }
        register()
        switch presentation {
        case .window:
            orderIn()
        case .sheet(let host):
            presentations += 1
            host.beginSheet(window)
        case let .delayed(delay, host):
            let show = DispatchWorkItem { [weak self] in
                guard let self, let window = self.window else { return }
                self.pending = nil
                if let host, host.isVisible {
                    self.presentations += 1
                    host.beginSheet(window)
                } else {
                    self.orderIn()
                    Dialogs.activate()
                }
            }
            pending = show
            DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: show)
        }
    }

    /// Takes the window off the screen, or keeps it from coming up if it is still waiting out its delay.
    func dismiss() {
        pending?.cancel()
        pending = nil
        if let window, let host = window.sheetParent { host.endSheet(window) }
        close()
        unregister()
    }

    private func orderIn() {
        presentations += 1
        window?.center()
        showWindow(nil)
    }

    private func register() {
        if !Self.registered.contains(where: { $0 === self }) { Self.registered.append(self) }
    }

    private func unregister() {
        Self.registered.removeAll { $0 === self }
    }

    // MARK: Closing

    /// A modal window's close button cancels its run; another window asks its model.
    func windowShouldClose(_ sender: NSWindow) -> Bool {
        if isModal {
            endModal(nil)
            return true
        }
        return target.shouldClose()
    }

    func windowDidBecomeMain(_ notification: Notification) {
        target.didBecomeMain()
    }

    func windowWillClose(_ notification: Notification) {
        target.didClose()
        unregister()
    }

    // MARK: Running modally

    /// Runs the window modally, as Create Archive's window is run, and returns what endModal(_:) was given.
    fileprivate func runModalSession() -> Any? {
        guard let window else { return nil }
        isModal = true
        defer { isModal = false }
        modalOutcome = nil
        presentations += 1
        register()
        Dialogs.activate()
        window.center()
        _ = NSApp.runModal(for: window)
        window.orderOut(nil)
        unregister()
        return modalOutcome
    }

    fileprivate func endModal(_ outcome: Any?) {
        modalOutcome = outcome
        NSApp.stopModal(withCode: outcome == nil ? .cancel : .OK)
    }
}

/// A window hosting `Root`, the SwiftUI view of `Model`, with the app's language manager in its environment.
final class Hosted<Model: HostedModel, Root: View>: HostWindow {
    let model: Model

    init(model: Model, spec: WindowSpec, localization: LocalizationManager = loc, @ViewBuilder root: (Model) -> Root) {
        self.model = model
        let hosting = NSHostingController(rootView: root(model).environment(localization))
        switch spec.sizing {
        case .fitContent: hosting.sizingOptions = [.preferredContentSize]
        case .resizable: hosting.sizingOptions = [.minSize]
        }
        if case .bridged(let options) = spec.chrome { hosting.sceneBridgingOptions = options } else { hosting.sceneBridgingOptions = [] }
        super.init(target: model, spec: spec, localization: localization, content: hosting)
    }

    required init?(coder: NSCoder) { fatalError("Hosted is made in code") }
}

extension Hosted where Model: ModalModel {
    /// Runs the window modally until the model finishes, or the user closes it, which cancels: nil.
    func runModally() -> Model.Outcome? {
        model.finish = { [weak self] outcome in self?.endModal(outcome) }
        return runModalSession() as? Model.Outcome
    }
}
