import AppKit

/// @witness OperationPresenterTests
@MainActor
protocol OperationPresenter {
    func begin(_ progress: OperationProgress, on host: NSWindow?) -> () -> Void
}
