import AppKit
import XCTest
@testable import PhantomArchiver

/// MainLoop, the app's one way to hand work to the main thread: blocks and timers on the main run loop in its common
/// modes, never the main dispatch queue, which takes nothing more while a block on it runs a window modally.
@MainActor
final class MainLoopTests: XCTestCase {
    /// No source of the app's names the main dispatch queue: what the app hands to the main thread goes through
    /// MainLoop.
    func testTheAppNeverUsesTheMainDispatchQueue() throws {
        let files = try XCTUnwrap(FileManager.default.enumerator(at: Repository.sources, includingPropertiesForKeys: nil))
        var found: [String] = []
        for case let url as URL in files where url.pathExtension == "swift" {
            let lines = try String(contentsOf: url, encoding: .utf8).components(separatedBy: "\n")
            for (index, line) in lines.enumerated() where line.contains("DispatchQueue.main") {
                found.append("\(url.lastPathComponent):\(index + 1)")
            }
        }
        XCTAssertEqual(found, [], "the main dispatch queue is used")
    }

    /// Work handed over for later runs once the caller has returned, and so does work after a delay, inside a window
    /// run modally too; work after a delay that is cancelled never runs.
    func testWorkAfterADelayRunsInAModalRunUnlessCancelled() {
        var ran: [String] = []
        MainLoop.after(0.1) { ran.append("after") }
        MainLoop.after(0.1) { ran.append("cancelled") }.invalidate()
        MainLoop.later { ran.append("later") }
        XCTAssertEqual(ran, [], "work ran before the caller returned")
        XCTAssertTrue(Hosting.runModally(until: { ran.contains("after") }), "the work after a delay waited for the window")
        XCTAssertEqual(ran, ["later", "after"])
    }
}
