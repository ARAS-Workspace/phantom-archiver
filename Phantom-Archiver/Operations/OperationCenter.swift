import Foundation

/// @witness LaunchQuestionsTests.testAnOperationIsWaitedFor
/// @witness ExtractOperationTests.testTheAppStaysBusyWhileTheQuarantineIsCarriedOver
/// @witness RARTests.testARarOperationCountsUntilItHasReported
/// @witness QuitTests
enum OperationCenter {
    private(set) static var running = 0
    private static var cancels: [UUID: () -> Void] = [:]
    private static var afterwards: [() -> Void] = []

    /// @witness QuitTests.testAYesCancelsEveryOperationAndQuitsOnceTheyHaveEnded
    static func cancelAll() {
        for cancel in cancels.values { cancel() }
    }

    /// @witness QuitTests.testAYesCancelsEveryOperationAndQuitsOnceTheyHaveEnded
    static func afterAll(_ action: @escaping () -> Void) {
        guard running > 0 else { return action() }
        afterwards.append(action)
    }

    static func begin(_ progress: OperationProgress? = nil) -> () -> Void {
        running += 1
        let id = UUID()
        if let progress { cancels[id] = { MainActor.assumeIsolated { progress.cancel() } } }
        var ended = false
        return {
            guard !ended else { return }
            ended = true
            running -= 1
            cancels[id] = nil
            guard running == 0 else { return }
            let waiting = afterwards
            afterwards = []
            for action in waiting { action() }
        }
    }
}
