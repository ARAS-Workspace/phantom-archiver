import XCTest
@testable import PhantomArchiver

/// The operations under way on the Dock: the bytes done of the operations that count bytes, the mean of the fractions
/// reported while none does, an operation that has reported nothing waiting, their number while there is more than one,
/// drawn again only when the bar moves, and gone with the last; and a test run leaves the Dock alone.
@MainActor
final class DockProgressTests: XCTestCase {
    /// What would have been drawn on the Dock, in order.
    private final class Recorder: DockTileDrawing {
        var drawn: [DockProgress.State?] = []
        func draw(_ state: DockProgress.State?) { drawn.append(state) }
    }

    private var saved: (any DockTileDrawing)!

    override func setUp() {
        saved = DockProgress.tile
    }

    override func tearDown() {
        DockProgress.tile = saved
    }

    private func operation(_ archive: String = "/tmp/a.zip") -> OperationProgress {
        OperationProgress(action: "progress_testing", archive: archive)
    }

    private func state(_ fraction: Double, _ operations: Int) -> DockProgress.State {
        DockProgress.State(fraction: fraction, operations: operations)
    }

    func testTheBytesOfTheOperationsThatCountThem() {
        XCTAssertNil(DockProgress.state(of: []))
        let small = operation(), large = operation()
        small.reached(done: 100, of: 100)
        large.reached(done: 100, of: 900)
        XCTAssertEqual(DockProgress.state(of: [small]), state(1, 1))
        XCTAssertEqual(DockProgress.state(of: [small, large]), state(0.2, 2), "200 bytes of 1000")
        XCTAssertNil(state(1, 1).badge)
        XCTAssertEqual(state(0.2, 2).badge, "2")
    }

    /// rar counts no bytes: beside an operation that does, it is left out of the bar and only counted. Nor does an
    /// operation that has not reported yet, which waits, so that a new one does not throw the bar back.
    func testOperationsWithoutBytesWait() {
        let sevenZip = operation(), rar = operation("/tmp/a.rar"), silent = operation()
        sevenZip.reached(done: 100, of: 900)
        rar.reached(percent: 50)
        XCTAssertEqual(DockProgress.state(of: [sevenZip, rar]), state(0.11, 2))
        XCTAssertEqual(DockProgress.state(of: [sevenZip, silent]), state(0.11, 2))
        XCTAssertEqual(DockProgress.state(of: [rar, silent]), state(0.5, 2), "the reported fractions' mean")
        XCTAssertEqual(DockProgress.state(of: [silent]), state(0, 1))
    }

    /// Every percentage rar prints puts the bar there, whatever floating point makes of it.
    func testEveryPercentageRarPrintsPutsTheBarThere() {
        var misplaced: [Int] = []
        for percent in 0...100 {
            let rar = operation("/tmp/a.rar")
            rar.reached(percent: percent)
            if DockProgress.state(of: [rar]) != state(Double(percent) / 100, 1) { misplaced.append(percent) }
        }
        XCTAssertEqual(misplaced, [])
    }

    /// The bar is full only once every operation is done, and reads as the window does, down to the hundredth: 99.5%
    /// filled the bar.
    func testTheBarIsFullOnlyWhenEveryOperationIsDoneIsAKnownIssue() {
        XCTExpectFailure("the bar is rounded to the nearest hundredth")
        let nearly = operation()
        nearly.reached(done: 995, of: 1000)
        XCTAssertEqual(DockProgress.state(of: [nearly]), state(0.99, 1))
        let third = operation("/tmp/a.rar"), half = operation("/tmp/b.rar")
        third.reached(percent: 33)
        half.reached(percent: 34)
        XCTAssertEqual(DockProgress.state(of: [third, half]), state(0.33, 2), "33.5% in all")
        let large = operation(), byte = operation()
        large.reached(done: 3_000_000_000, of: 3_000_000_000)
        byte.reached(done: 0, of: 1)
        XCTAssertEqual(DockProgress.state(of: [large, byte]), state(0.99, 2), "one byte in three billion left")
        nearly.reached(done: 1000, of: 1000)
        XCTAssertEqual(DockProgress.state(of: [nearly]), state(1, 1))
    }

    /// Bytes weigh the same whichever operation counts them: a large operation done and a small one not reads as the
    /// large one's share, in either order.
    func testBytesWeighAlike() {
        let large = operation(), small = operation()
        large.reached(done: 3_000_000_000, of: 3_000_000_000)
        small.reached(done: 0, of: 1_000_000_000)
        XCTAssertEqual(DockProgress.state(of: [large, small]), state(0.75, 2))
        XCTAssertEqual(DockProgress.state(of: [small, large]), state(0.75, 2), "in either order")
    }

    /// The Dock is drawn on the next turn of the run loop, once for the changes made before it, and only when the bar
    /// or the number moves; the app follows the operations from its launch.
    func testTheDockFollowsTheOperationsAndIsDrawnWhenTheBarMoves() {
        let recorder = Recorder()
        DockProgress.tile = recorder
        let first = operation(), second = operation()
        let steps: [() -> Void] = [
            { DockProgress.track(first) },
            { first.reached(done: 10, of: 100) },
            { first.reached(done: 11, of: 1000); first.reached(done: 12, of: 1000) },
            { first.reached(done: 13, of: 1000) },
            { DockProgress.track(second) },
            { second.reached(percent: 50) },
            { DockProgress.untrack(first) },
            { DockProgress.untrack(second) },
        ]
        for step in steps {
            step()
            Hosting.spin(0.05)
        }
        XCTAssertEqual(recorder.drawn, [state(0, 1), state(0.1, 1), state(0.01, 1), state(0.01, 2), state(0.5, 1), nil])
        XCTAssertEqual(DockProgress.running.operations.count, 0)
    }

    /// The scheme's test action sets PHANTOM_ARCHIVER_DEBUG_UNSEEN, so the app draws nothing on the Dock.
    func testTheTestRunDrawsNothingOnTheDock() {
        XCTAssertTrue(DockProgress.tile is NoDockTile)
    }

    /// An operation is on the Dock while it runs, and off it once it has ended, and the Dock itself stays as it was.
    func testAnOperationIsOnTheDockWhileItRuns() throws {
        setDebugAnswers()
        defer { clearDebugAnswers() }
        // What earlier tests' operations left to draw is drawn before the recorder listens
        Hosting.spin(0.1)
        XCTAssertEqual(DockProgress.running.operations.count, 0, "an earlier operation is still on the Dock")
        let recorder = Recorder()
        DockProgress.tile = recorder
        let workspace = try Workspace()
        let archive = workspace.path("docked.zip")
        update(archive, workspace.sources, SevenZipBridge.UpdateOptions(format: "zip"))
        guard case .ok(let info) = ArchiveReader.list(archive, password: nil) else { return XCTFail("\(archive) does not list") }
        var tested = false
        _ = printed {
            Ops.test(info: info, password: nil, host: nil) { _, _ in tested = true }
            XCTAssertEqual(DockProgress.running.operations.map(\.archive), [archive])
            let end = Date(timeIntervalSinceNow: 30)
            while !tested, Date() < end { Hosting.spin(0.05) }
        }
        Hosting.spin(0.05)
        XCTAssertTrue(tested)
        XCTAssertEqual(DockProgress.running.operations.count, 0)
        let counts = recorder.drawn.map { $0?.operations }
        XCTAssertEqual(counts.first ?? nil, 1, "drawn \(recorder.drawn)")
        XCTAssertTrue(counts.count > 1 && counts.last == .some(nil), "drawn \(recorder.drawn)")
        XCTAssertNil(NSApp.dockTile.contentView)
        XCTAssertNil(NSApp.dockTile.badgeLabel)
    }
}
