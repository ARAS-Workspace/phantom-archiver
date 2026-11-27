import AppKit
import SwiftUI

/// @witness HostWindowTests.testAWindowFollowsItsContent
/// @witness HostWindowTests.testTheTitleFollowsTheLanguage
struct WindowSpec {
    enum Sizing {
        case fitContent
        case resizable(min: NSSize, initial: NSSize)
    }

    var title: @MainActor (LocalizationManager) -> String
    var style: NSWindow.StyleMask = [.titled, .closable]
    var sizing: Sizing = .fitContent
    var subtitle: (@MainActor (LocalizationManager) -> String)?
    var toolbar: ToolbarSpec?
}
