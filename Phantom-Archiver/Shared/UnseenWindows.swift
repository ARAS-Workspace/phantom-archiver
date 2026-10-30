import AppKit

/// @witness UnseenWindowsTests
/// @witness HostWindowTests.testWithoutTheVariableAHostedWindowIsSeen
enum UnseenWindows {
    static var isOn: Bool { DebugVariable.unseen.value() != nil }

    @MainActor static func apply(to window: NSWindow?) {
        guard isOn, let window else { return }
        window.alphaValue = 0
        window.ignoresMouseEvents = true
    }
}
