import Foundation
import Observation

/// The model of a window HostWindow hosts: whether the window takes the menus' commands and which, whether it may
/// close, and what happens when it has closed. Its SwiftUI content reads it, and Observation draws the content again
/// when it changes.
@MainActor
protocol HostedModel: AnyObject, Observable {
    /// Whether the window answers the menus' commands at all; one that does not leaves them to the window behind it.
    var handlesCommands: Bool { get }
    func canPerform(_ command: Command) -> Bool
    func perform(_ command: Command)
    /// Whether the window may close now, asked when the user closes it.
    func shouldClose() -> Bool
    func didClose()
    /// The window has become the main one, as the user clicked it or the app brought it forward.
    func didBecomeMain()
    /// What the toolbar's search field holds, as it is typed.
    func search(_ text: String)
}

extension HostedModel {
    var handlesCommands: Bool { false }
    func canPerform(_ command: Command) -> Bool { false }
    func perform(_ command: Command) {}
    func shouldClose() -> Bool { true }
    func didClose() {}
    func didBecomeMain() {}
    func search(_ text: String) {}
}

/// The model of a window run modally: it finishes the run with an outcome, or with nil when the user cancels.
@MainActor
protocol ModalModel: HostedModel {
    associatedtype Outcome
    var finish: (Outcome?) -> Void { get set }
}
