import AppKit

/// @witness PromptWindowTests.testTheWindowHasNoTitleNorCloseButton
@MainActor
enum PromptWindow {
    static func make(_ model: PromptModel) -> HostedAppKit<PromptModel> {
        HostedAppKit(model: model, spec: WindowSpec(chrome: .appKit(title: { _ in "" }), style: [.titled])) {
            PromptController(model: $0, localization: $1)
        }
    }

    static func run(_ model: PromptModel) -> PromptModel.Reply? {
        let window = make(model)
        defer { window.close() }
        return window.runModally()
    }
}
