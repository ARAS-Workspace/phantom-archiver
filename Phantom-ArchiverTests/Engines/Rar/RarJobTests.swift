import XCTest
@testable import PhantomArchiver

/// RarJob reads everything the tool writes, in order, before it hands the result on: a tool that writes fast and
/// quits at once leaves its last lines in the pipe as it ends. The pipe was read by its handler and once more as the
/// tool ended, on two queues, so a line could come after the result was made, or out of its place; 600 runs of this
/// test never caught it, and it stays as a guard. A script stands in for rar, through RarPath in the argument domain,
/// never saved.
final class RarJobTests: XCTestCase {
    private var workspace: Workspace!
    private var savedArguments: [String: Any] = [:]

    override func setUpWithError() throws {
        workspace = try Workspace()
        let script = workspace.path("fast-tool")
        try Data("#!/bin/sh\nseq 1 5000 | sed 's/^/line /'\n".utf8).write(to: URL(fileURLWithPath: script))
        chmod(script, 0o755)
        let defaults = UserDefaults.standard
        savedArguments = defaults.volatileDomain(forName: UserDefaults.argumentDomain)
        defaults.setVolatileDomain(savedArguments.merging(["RarPath": script]) { $1 }, forName: UserDefaults.argumentDomain)
    }

    override func tearDown() {
        UserDefaults.standard.setVolatileDomain(savedArguments, forName: UserDefaults.argumentDomain)
        workspace = nil
    }

    func testEverythingTheToolWritesIsInTheResultInItsOrder() {
        let expected = (1...5000).map { "line \($0)" }
        for run in 1...200 {
            let done = expectation(description: "run \(run)")
            var output = ""
            let job = RarJob()
            job.start([]) { result in
                output = result.output
                done.fulfill()
            }
            wait(for: [done], timeout: 60)
            withExtendedLifetime(job) {}
            let lines = output.split(separator: "\n").map(String.init)
            XCTAssertEqual(lines.count, expected.count, "run \(run): lines missing")
            XCTAssertTrue(lines == expected, "run \(run): lines out of their order")
        }
    }

    /// Output that comes after the tool has ended (here from a process it left behind, holding the pipe) is in the
    /// result too: the result waits for the end of the output as well as for the tool's end.
    func testOutputAfterTheToolHasEndedIsInTheResult() throws {
        let script = workspace.path("late-tool")
        try Data("#!/bin/sh\necho first\n(sleep 0.5; echo late) &\n".utf8).write(to: URL(fileURLWithPath: script))
        chmod(script, 0o755)
        let defaults = UserDefaults.standard
        defaults.setVolatileDomain(savedArguments.merging(["RarPath": script]) { $1 }, forName: UserDefaults.argumentDomain)
        let done = expectation(description: "ended")
        var output = ""
        let job = RarJob()
        job.start([]) { result in
            output = result.output
            done.fulfill()
        }
        wait(for: [done], timeout: 30)
        withExtendedLifetime(job) {}
        XCTAssertEqual(output.split(separator: "\n").map(String.init), ["first", "late"])
    }
}
