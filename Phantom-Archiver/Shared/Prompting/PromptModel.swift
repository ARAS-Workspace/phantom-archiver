import AppKit
import Observation

/// @witness PromptWindowTests.testTheWindowDrawsInTheLanguageItIsGiven
struct Phrase: ExpressibleByStringLiteral {
    let read: (LocalizationManager) -> String

    init(read: @escaping (LocalizationManager) -> String) { self.read = read }

    init(stringLiteral text: String) { read = { _ in text } }

    static func text(_ text: String) -> Phrase { Phrase { _ in text } }

    static func key(_ key: String, _ args: CVarArg...) -> Phrase {
        Phrase { String(format: $0.t(key), arguments: args) }
    }
}

/// @witness PromptWindowTests.testAReplyNamesTheButtonTheBoxesAndThePassword
/// @witness PromptWindowTests.testTheBoxesReachTheReply
@MainActor
@Observable
final class PromptModel: ModalModel {
    enum Icon { case app, caution, lock }

    struct Reply: Equatable {
        var button: Int
        var suppressed = false
        var chosen: [Int] = []
        var password = ""
    }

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
    let cancelButton: Int?
    let suppression: Phrase?
    var suppressed = false
    let choices: [Choice]
    var chosen: [Bool]
    let asksPassword: Bool
    var password = ""
    var showsPassword = false
    let details: String?
    @ObservationIgnored var finish: (Reply?) -> Void = { _ in }

    init(icon: Icon = .app, title: Phrase, message: Phrase, buttons: [Phrase], cancelButton: Int? = nil,
         suppression: Phrase? = nil, choices: [Choice] = [], asksPassword: Bool = false, details: String? = nil) {
        self.icon = icon
        self.title = title
        self.message = message
        self.buttons = buttons
        self.cancelButton = cancelButton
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
