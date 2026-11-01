import XCTest
@testable import PhantomArchiver

/// Quitting while operations run: with none running the app quits at once; with some running it asks first, a no
/// keeps them running, and a yes cancels every one and answers AppKit once they have all ended, so nothing is left
/// half written and an extraction's quarantine is carried over before the app is gone. AppKit is never answered for
/// real: the test takes the answer.
@MainActor
final class QuitTests: XCTestCase {
    private var replies: [Bool] = []
    private var reply: ((Bool) -> Void)?

    override func setUp() {
        setDebugAnswers()
        reply = AppDelegate.shared.replyToTermination
        AppDelegate.shared.replyToTermination = { [unowned self] in replies.append($0) }
    }

    override func tearDown() {
        if let reply { AppDelegate.shared.replyToTermination = reply }
        clearDebugAnswers()
    }

    /// An operation as runJob registers one: counted with its progress, and ended a turn after it is cancelled, as a
    /// job's completion comes.
    private func operation() -> (end: () -> Void, cancelled: () -> Bool) {
        let progress = OperationProgress(action: "extract", archive: "a.zip")
        var cancelled = false
        let end = OperationCenter.begin(progress)
        progress.onCancel = {
            cancelled = true
            MainLoop.later { end() }
        }
        addTeardownBlock { end() }
        return (end, { cancelled })
    }

    func testWithNothingRunningTheAppQuitsAtOnce() {
        XCTAssertEqual(OperationCenter.running, 0)
        XCTAssertEqual(AppDelegate.shared.applicationShouldTerminate(NSApp), .terminateNow)
        XCTAssertEqual(replies, [])
    }

    func testANoKeepsTheOperationsRunning() {
        let running = operation()
        var answer: NSApplication.TerminateReply?
        withEnvironment([.confirm: "no"]) { answer = AppDelegate.shared.applicationShouldTerminate(NSApp) }
        XCTAssertEqual(answer, .terminateCancel)
        XCTAssertTrue(Hosting.drainLater())
        XCTAssertFalse(running.cancelled(), "an operation was cancelled although the user stayed")
        XCTAssertEqual(OperationCenter.running, 1)
        XCTAssertEqual(replies, [])
    }

    /// A yes cancels the operations running, not one that has already ended.
    func testAYesCancelsEveryOperationAndQuitsOnceTheyHaveEnded() {
        let ended = operation()
        ended.end()
        let first = operation(), second = operation()
        XCTAssertEqual(AppDelegate.shared.applicationShouldTerminate(NSApp), .terminateLater)
        XCTAssertTrue(first.cancelled() && second.cancelled(), "not every operation was cancelled")
        XCTAssertFalse(ended.cancelled(), "an operation that had ended was cancelled")
        XCTAssertEqual(replies, [], "AppKit was answered before the operations ended")
        XCTAssertTrue(Hosting.drainLater())
        XCTAssertEqual(OperationCenter.running, 0)
        XCTAssertEqual(replies, [true])
    }
}
