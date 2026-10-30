import Foundation

/// @witness LaunchQuestionsTests.testAnOperationIsWaitedFor
/// @witness ExtractOperationTests.testTheAppStaysBusyWhileTheQuarantineIsCarriedOver
/// @witness RARTests.testARarOperationCountsUntilItHasReported
enum OperationCenter {
    private(set) static var running = 0

    static func begin() -> () -> Void {
        running += 1
        var ended = false
        return {
            guard !ended else { return }
            ended = true
            running -= 1
        }
    }
}
