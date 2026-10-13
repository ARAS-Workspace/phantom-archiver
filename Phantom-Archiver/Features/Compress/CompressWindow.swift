import AppKit

/// Create Archive's window, run modally in the middle of the screen: it returns the options chosen, or nil when the
/// user cancels with Cancel, Esc or the close button.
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
