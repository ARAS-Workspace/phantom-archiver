import AppKit

/// @witness OperationPresenterTests.testTheAppPresentsItsOperationsWithTheProgressWindowAndTheDock
/// @witness ProgressWindowTests.testALongOperationShowsAWindowUntilItEnds
/// @witness DockProgressTests.testAnOperationIsOnTheDockWhileItRuns
struct ProgressPresenter: OperationPresenter {
    func begin(_ progress: OperationProgress, on host: NSWindow?) -> () -> Void {
        let window = ProgressWindow.present(progress, on: host)
        DockProgress.track(progress)
        return {
            window.dismiss()
            DockProgress.untrack(progress)
        }
    }
}
