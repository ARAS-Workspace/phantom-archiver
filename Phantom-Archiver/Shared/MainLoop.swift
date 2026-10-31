import Foundation

enum MainLoop {
    /// @witness ArchiveWindowViewTests.testTheEmptyWindowOffersOpenAndNew
    /// @witness ArchiveWindowTests.testArchivesDroppedAloneOpenInTheirOwnWindows
    /// @witness ArchiveWindowTests.testItemsDroppedOntoAnOpenArchiveOpenOrCreateArchives
    /// @witness ModelViewControllerTests.testAModalRunFromTheMainQueueFollowsTheModel
    static func later(_ action: @escaping @MainActor () -> Void) {
        RunLoop.main.perform(inModes: [.common]) { MainActor.assumeIsolated(action) }
    }
}
