import Foundation
import Observation

/// @witness HostWindowCommandTests.testAWindowWhoseModelTakesNoCommandsLetsThemPass
/// @witness HostWindowCommandTests.testAMenuCommandReachesTheModelThroughTheResponderChain
@MainActor
protocol HostedModel: AnyObject, Observable {
    var handlesCommands: Bool { get }
    func canPerform(_ command: Command) -> Bool
    func perform(_ command: Command)
    func shouldClose() -> Bool
    func didClose()
    func didBecomeMain()
    func search(_ text: String)
    func isOn(_ command: Command) -> Bool
}

extension HostedModel {
    var handlesCommands: Bool { false }
    func canPerform(_ command: Command) -> Bool { false }
    func perform(_ command: Command) {}
    func shouldClose() -> Bool { true }
    func didClose() {}
    func didBecomeMain() {}
    func search(_ text: String) {}
    func isOn(_ command: Command) -> Bool { false }
}

@MainActor
protocol ModalModel: HostedModel {
    associatedtype Outcome
    var finish: (Outcome?) -> Void { get set }
}
