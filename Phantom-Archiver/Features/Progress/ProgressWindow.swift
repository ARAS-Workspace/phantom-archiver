import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// @witness ProgressWindowTests
@MainActor
enum ProgressWindow {
    static let showDelay: TimeInterval = 0.3

    static func make(_ progress: OperationProgress) -> Hosted<OperationProgress, OperationProgressView> {
        let icon = icon(for: progress.archive)
        return Hosted(model: progress, spec: WindowSpec(chrome: .appKit(title: { _ in AppInfo.name }), style: [.titled])) {
            OperationProgressView(model: $0, icon: icon)
        }
    }

    /// @witness ProgressWindowTests.testAnInstantOperationNeverShowsTheWindow
    /// @witness ProgressWindowTests.testALongOperationShowsAWindowUntilItEnds
    /// @witness ProgressWindowTests.testOnAVisibleArchiveWindowItIsASheet
    static func present(_ progress: OperationProgress, on host: NSWindow?) -> HostWindow {
        let window = make(progress)
        window.present(.delayed(showDelay, host: host))
        return window
    }

    /// @witness ProgressWindowTests.testTheIconIsTheArchivesOwnOrItsTypes
    static func icon(for archive: String) -> NSImage {
        if FileManager.default.fileExists(atPath: archive) { return NSWorkspace.shared.icon(forFile: archive) }
        return icon(ofType: (archive as NSString).pathExtension)
    }

    static func icon(ofType pathExtension: String) -> NSImage {
        NSWorkspace.shared.icon(for: UTType(filenameExtension: pathExtension) ?? .data)
    }
}
