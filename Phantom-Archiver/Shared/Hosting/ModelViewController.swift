import AppKit
import Observation

/// @witness ModelViewControllerTests
@MainActor
class ModelViewController: NSViewController {
    let localization: LocalizationManager
    let controls = ControlActions()

    init(localization: LocalizationManager) {
        self.localization = localization
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("ModelViewController is made in code") }

    func build() -> NSView { NSView() }

    func render() {}

    override func loadView() {
        view = build()
        follow()
    }

    /// @witness PreviewCatalogTests.testEveryEntryDrawsInBothLanguagesAndSchemesAndFollowsASwitch
    func retitle(_ list: NSPopUpButton, _ titles: [String]) {
        for (index, title) in titles.enumerated() { list.item(at: index)?.title = title }
        list.invalidateIntrinsicContentSize()
    }

    /// @witness ModelViewControllerTests.testTheWindowFitsItsContent
    func fit() {
        let size = view.fittingSize
        guard view.frame.size != size else { return }
        if let window = view.window, window.contentViewController === self { window.setContentSize(size) } else { view.frame.size = size }
    }

    /// @witness ModelViewControllerTests.testTheContentFollowsTheModelAndTheLanguage
    /// @witness ModelViewControllerTests.testAModalRunFromTheMainQueueFollowsTheModel
    private func follow() {
        withObservationTracking { render() } onChange: { [weak self] in
            MainLoop.later { self?.follow() }
        }
        fit()
    }
}

/// @witness ModelViewControllerTests.testTheControlsWriteToTheModel
@MainActor
final class ControlActions: NSObject, NSTextFieldDelegate {
    private var actions: [ObjectIdentifier: () -> Void] = [:]
    private var edits: [ObjectIdentifier: (String) -> Void] = [:]

    func on(_ control: NSControl, _ action: @escaping () -> Void) {
        actions[ObjectIdentifier(control)] = action
        control.target = self
        control.action = #selector(act(_:))
    }

    func edits(_ field: NSTextField, _ write: @escaping (String) -> Void) {
        edits[ObjectIdentifier(field)] = write
        field.delegate = self
    }

    @objc private func act(_ sender: NSControl) {
        actions[ObjectIdentifier(sender)]?()
    }

    func controlTextDidChange(_ notification: Notification) {
        guard let field = notification.object as? NSTextField else { return }
        edits[ObjectIdentifier(field)]?(field.stringValue)
    }
}
