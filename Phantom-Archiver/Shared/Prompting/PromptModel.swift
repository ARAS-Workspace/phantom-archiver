import AppKit
import Observation

/// A text as the question window reads it: one already in the app's language, as a question arrives, or one read in the
/// language the window is drawn in, as the previews give.
struct Phrase {
    let read: @MainActor (LocalizationManager) -> String

    static func text(_ text: String) -> Phrase { Phrase { _ in text } }

    static func key(_ key: String, _ args: CVarArg...) -> Phrase {
        Phrase { String(format: $0.t(key), arguments: args) }
    }
}

/// A question as the app asks it in its own window: an icon, a title and a message, what the question adds (boxes to
/// tick, a password, an error's details, a box against seeing it again) and its buttons, the first of which Return
/// presses and the one named Cancel Esc. It finishes with the reply.
@MainActor
@Observable
final class PromptModel: ModalModel {
    enum Icon { case app, caution, lock }

    /// The button pressed, 0 for the first; whether the box against seeing the question again was ticked; the boxes
    /// ticked, by their place; the password typed.
    struct Reply: Equatable {
        var button: Int
        var suppressed = false
        var chosen: [Int] = []
        var password = ""
    }

    /// A box to tick, with a line beneath it, orange when it warns.
    struct Choice {
        let title: Phrase
        let detail: Phrase
        let warns: Bool
        let isOn: Bool
    }

    let icon: Icon
    let title: Phrase
    let message: Phrase
    let buttons: [Phrase]
    /// The first button destroys something
    let destructive: Bool
    /// The button Esc presses; none, as for an alert without Cancel
    let cancelButton: Int?
    let suppression: Phrase?
    var suppressed = false
    let choices: [Choice]
    var chosen: [Bool]
    let asksPassword: Bool
    var password = ""
    var showsPassword = false
    /// An error's whole output, shown beneath its message
    let details: String?
    @ObservationIgnored var finish: (Reply?) -> Void = { _ in }

    init(icon: Icon = .app, title: Phrase, message: Phrase, buttons: [Phrase], cancelButton: Int? = nil, destructive: Bool = false,
         suppression: Phrase? = nil, choices: [Choice] = [], asksPassword: Bool = false, details: String? = nil) {
        self.icon = icon
        self.title = title
        self.message = message
        self.buttons = buttons
        self.cancelButton = cancelButton
        self.destructive = destructive
        self.suppression = suppression
        self.choices = choices
        chosen = choices.map(\.isOn)
        self.asksPassword = asksPassword
        self.details = details
    }

    func press(_ button: Int) {
        finish(Reply(button: button, suppressed: suppression != nil && suppressed, chosen: chosen.indices.filter { chosen[$0] },
                     password: password))
    }
}
