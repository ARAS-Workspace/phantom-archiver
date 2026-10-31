import Foundation

/// @witness MainLoopTests
enum MainLoop {
    /// @witness ArchiveWindowViewTests.testTheEmptyWindowOffersOpenAndNew
    /// @witness ArchiveWindowTests.testArchivesDroppedAloneOpenInTheirOwnWindows
    /// @witness ArchiveWindowTests.testItemsDroppedOntoAnOpenArchiveOpenOrCreateArchives
    /// @witness ModelViewControllerTests.testAModalRunFromTheMainQueueFollowsTheModel
    /// @witness SevenZipBridgeTests.testAnotherJobReportsWhileACompletionRunsAWindowModally
    static func later(_ action: @escaping @MainActor () -> Void) {
        RunLoop.main.perform(inModes: [.common]) { MainActor.assumeIsolated(action) }
    }

    /// @witness MainLoopTests.testWorkAfterADelayRunsInAModalRunUnlessCancelled
    @discardableResult
    static func after(_ seconds: TimeInterval, _ action: @escaping @MainActor () -> Void) -> Timer {
        let timer = Timer(timeInterval: seconds, repeats: false) { _ in MainActor.assumeIsolated(action) }
        RunLoop.main.add(timer, forMode: .common)
        return timer
    }
}
