import AppKit

/// @witness CompressWindowTests.testEscCancels
/// @witness CompressWindowTests.testTheCloseButtonCancels
/// @witness CompressWindowTests.testTheWindowIsTitledInTheAppsLanguage
@MainActor
enum CompressWindow {
    static func make(_ model: CompressFormModel) -> HostedAppKit<CompressFormModel> {
        HostedAppKit(model: model, spec: WindowSpec(chrome: .appKit(title: { loc in loc.t("compress_title") }))) {
            CompressFormController(model: $0, localization: $1)
        }
    }

    static func run(_ model: CompressFormModel) -> CompressOptions? {
        let window = make(model)
        defer { window.close() }
        return window.runModally()
    }

    /// @witness ArchiveWindowTests.testItemsDroppedOntoAnOpenArchiveOpenOrCreateArchives
    /// @witness CommandLineModeTests.testTheCompressDialogWaitsForTheUser
    static func present(_ model: CompressFormModel, on host: NSWindow?, completion: @escaping (CompressOptions?) -> Void) {
        guard let host, host.isVisible else { return completion(run(model)) }
        let window = make(model)
        model.finish = { [weak window] outcome in
            window?.dismiss()
            completion(outcome)
        }
        window.present(.sheet(on: host))
    }
}
