import AppKit
import SwiftUI

/// @witness SceneBridgingTests
/// @witness HostWindowTests.testAWindowFollowsItsContent
/// @witness HostWindowTests.testABridgedTitleIsThereFromTheStartAndFollowsTheLanguage
struct WindowSpec {
    enum Chrome {
        case appKit(title: @MainActor (LocalizationManager) -> String)
        case bridged(NSHostingSceneBridgingOptions)
    }

    enum Sizing {
        case fitContent
        case resizable(min: NSSize, initial: NSSize)
    }

    var chrome: Chrome
    var style: NSWindow.StyleMask = [.titled, .closable]
    var sizing: Sizing = .fitContent
    var subtitle: (@MainActor (LocalizationManager) -> String)?
    var toolbar: ToolbarSpec?
}
