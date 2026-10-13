import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// The window an operation shows while it runs, titled with the app's name and without a close button: it comes up
/// once the operation has run for showDelay, as a sheet on the archive window when that is up, and an operation that
/// finishes sooner shows nothing.
@MainActor
enum ProgressWindow {
    /// A window ordered in and out within a few milliseconds left the next NSAlert.runModal returning at once.
    static let showDelay: TimeInterval = 0.3

    static func make(_ progress: OperationProgress) -> Hosted<OperationProgress, OperationProgressView> {
        let icon = icon(for: progress.archive)
        return Hosted(model: progress, spec: WindowSpec(chrome: .appKit(title: { _ in AppInfo.name }), style: [.titled])) {
            OperationProgressView(model: $0, icon: icon)
        }
    }

    /// The window for `progress`, on its way up; the operation dismisses it when it ends.
    static func present(_ progress: OperationProgress, on host: NSWindow?) -> HostWindow {
        let window = make(progress)
        window.present(.delayed(showDelay, host: host))
        return window
    }

    /// The archive's own icon while it is there, as when it is extracted; the icon of its type while it is still to be
    /// made.
    static func icon(for archive: String) -> NSImage {
        if FileManager.default.fileExists(atPath: archive) { return NSWorkspace.shared.icon(forFile: archive) }
        return icon(ofType: (archive as NSString).pathExtension)
    }

    static func icon(ofType pathExtension: String) -> NSImage {
        NSWorkspace.shared.icon(for: UTType(filenameExtension: pathExtension) ?? .data)
    }
}
