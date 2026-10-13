import AppKit

/// The question window, run modally in the middle of the screen, without a title or a close button, as an alert: it
/// returns the reply once a button is pressed.
@MainActor
enum PromptWindow {
    static func make(_ model: PromptModel) -> Hosted<PromptModel, PromptView> {
        Hosted(model: model, spec: WindowSpec(chrome: .appKit(title: { _ in "" }), style: [.titled])) { PromptView(model: $0) }
    }

    static func run(_ model: PromptModel) -> PromptModel.Reply? {
        let window = make(model)
        defer { window.close() }
        return window.runModally()
    }
}
