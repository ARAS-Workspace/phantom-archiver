import AppKit
import SwiftUI

/// How a hosted window looks: where its title and toolbar come from, its style and how it is sized.
struct WindowSpec {
    /// The title and toolbar come from AppKit or from SwiftUI, never from both.
    enum Chrome {
        /// A title HostWindow sets from the language manager and sets again whenever the language changes.
        case appKit(title: @MainActor (LocalizationManager) -> String)
        /// What the SwiftUI content gives (.navigationTitle, .navigationSubtitle, .toolbar), bridged into the window.
        case bridged(NSHostingSceneBridgingOptions)
    }

    enum Sizing {
        /// As large as the content asks to be, following it as it grows or shrinks.
        case fitContent
        /// Resizable by the user down to `min`, starting at `initial`.
        case resizable(min: NSSize, initial: NSSize)
    }

    var chrome: Chrome
    var style: NSWindow.StyleMask = [.titled, .closable]
    var sizing: Sizing = .fitContent
    /// A subtitle HostWindow sets from the language manager, with an AppKit title.
    var subtitle: (@MainActor (LocalizationManager) -> String)?
    /// A toolbar AppKit builds, with an AppKit title.
    var toolbar: ToolbarSpec?
}
