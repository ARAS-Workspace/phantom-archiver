import AppKit

/// @witness CompressWindowTests.testEscCancels
/// @witness CompressWindowTests.testTheCloseButtonCancels
/// @witness CompressWindowTests.testTheWindowIsTitledInTheAppsLanguage
@MainActor
enum CompressWindow {
    static func make(_ model: CompressFormModel) -> Hosted<CompressFormModel, CompressFormView> {
        Hosted(model: model, spec: WindowSpec(chrome: .appKit(title: { loc in loc.t("compress_title") }))) {
            CompressFormView(model: $0)
        }
    }

    static func run(_ model: CompressFormModel) -> CompressOptions? {
        let window = make(model)
        defer { window.close() }
        return window.runModally()
    }
}
