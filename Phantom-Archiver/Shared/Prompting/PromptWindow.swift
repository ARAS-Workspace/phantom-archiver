import AppKit

/// @witness PromptWindowTests.testTheWindowHasNoTitleNorCloseButton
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
