import SwiftUI
@testable import PhantomArchiver

/// A hosted window's model the HostWindow tests set as they need: its text, whether it may close, whether it takes
/// commands and which, which are on, and what it was told.
@MainActor @Observable
final class TestModel: HostedModel {
    var text = "short"
    var closeAllowed = true
    var takesCommands = false
    var allowed: Set<Command> = []
    var on: Set<Command> = []
    private(set) var performed: [Command] = []
    private(set) var closed = 0

    var handlesCommands: Bool { takesCommands }
    func canPerform(_ command: Command) -> Bool { allowed.contains(command) }
    func perform(_ command: Command) { performed.append(command) }
    func shouldClose() -> Bool { closeAllowed }
    func didClose() { closed += 1 }
    func isOn(_ command: Command) -> Bool { on.contains(command) }
}

struct TestView: View {
    let model: TestModel
    var body: some View { Text(verbatim: model.text).padding(20) }
}

/// A view whose title SwiftUI bridges into the window, in the language of the manager it is given.
struct TitledView: View {
    @Environment(LocalizationManager.self) private var loc
    let model: TestModel
    var body: some View { Color.clear.frame(width: 240, height: 120).navigationTitle(loc.t("prefs_title")) }
}

/// A modal window's model: OK finishes with "ok", Cancel with nil.
@MainActor @Observable
final class AskModel: ModalModel {
    @ObservationIgnored var finish: (String?) -> Void = { _ in }
}

struct AskView: View {
    let model: AskModel
    var body: some View {
        HStack {
            Button { model.finish(nil) } label: { Text(verbatim: "Cancel") }.keyboardShortcut(.cancelAction)
            Button { model.finish("ok") } label: { Text(verbatim: "OK") }.keyboardShortcut(.defaultAction)
        }
        .padding(20)
    }
}
