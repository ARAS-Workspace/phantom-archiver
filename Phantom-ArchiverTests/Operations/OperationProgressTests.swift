import XCTest
@testable import PhantomArchiver

/// What an operation shows while it runs, on a clock of the test's own: "Preparing…" until it reaches an item, the size
/// done of the total from the 7-Zip library or rar's percentage, the time left once it has run 2 s and come 2% of the
/// way, each item logged once, and Cancel acting once. Each test puts back the language it found.
@MainActor
final class OperationProgressTests: XCTestCase {
    private var language: LocalizationManager.Language!
    private var savedLanguage: Any?
    private var clock = Date(timeIntervalSince1970: 1_000_000)

    override func setUp() {
        language = loc.current
        savedLanguage = UserDefaults.standard.object(forKey: LocalizationManager.defaultsKey)
        loc.current = .en
    }

    override func tearDown() {
        loc.current = language
        UserDefaults.standard.set(savedLanguage, forKey: LocalizationManager.defaultsKey)
    }

    private func progress() -> OperationProgress {
        OperationProgress(action: "progress_extracting", archive: "/tmp/a.zip") { [unowned self] in clock }
    }

    private func pass(_ seconds: TimeInterval) { clock += seconds }

    private func sizeOf(_ done: Int64, _ total: Int64) -> String {
        loc.t("progress_size_of", Fmt.size(done), Fmt.size(total))
    }

    private func left(_ seconds: TimeInterval) -> String { " · " + loc.t("progress_left", OperationProgress.duration(seconds, loc)) }

    /// The title takes the archive's name, and the step the operation is on when it takes more than one.
    func testTheTitleNamesTheArchiveAndTheStep() {
        XCTAssertEqual(progress().title(loc), loc.t("progress_extracting", "a.zip"))
        let packing = OperationProgress(action: "progress_packing", archive: "/tmp/b.tar.gz", step: " (1/2)")
        XCTAssertEqual(packing.title(loc), loc.t("progress_packing", "b.tar.gz") + " (1/2)")
    }

    func testBeforeAnyProgressItPrepares() {
        let progress = progress()
        XCTAssertEqual(progress.status(loc), loc.t("progress_preparing"))
        XCTAssertEqual(progress.detail(loc), "")
        XCTAssertNil(progress.fraction)
        XCTAssertEqual(progress.log, [])
    }

    func testEachItemIsShownAndLoggedOnce() {
        let progress = progress()
        for item in ["a.txt", "a.txt", "dir/b.txt", "a.txt"] { progress.reached(item: item) }
        XCTAssertEqual(progress.status(loc), "a.txt")
        XCTAssertEqual(progress.log, ["a.txt", "dir/b.txt", "a.txt"])
    }

    /// The 7-Zip library counts bytes: the size done of the total, then the time left once 2 s have passed and 2% is
    /// done, worked out from the pace so far; none at the end, and a total of 0 says nothing.
    func testTheSizeDoneAndTheTimeLeft() {
        let progress = progress()
        progress.reached(done: 0, of: 0)
        XCTAssertNil(progress.fraction)
        pass(1)
        progress.reached(done: 500, of: 1000)
        XCTAssertEqual(progress.fraction, 0.5)
        XCTAssertEqual(progress.size, OperationProgress.Size(done: 500, total: 1000))
        XCTAssertEqual(progress.detail(loc), sizeOf(500, 1000), "a time left before 2 s")
        pass(3)
        XCTAssertEqual(progress.detail(loc), sizeOf(500, 1000) + left(4))
        progress.reached(done: 10, of: 1000)
        XCTAssertEqual(progress.detail(loc), sizeOf(10, 1000), "a time left before 2%")
        progress.reached(done: 20, of: 1000)
        XCTAssertEqual(progress.detail(loc), sizeOf(20, 1000) + left(196))
        progress.reached(done: 1500, of: 1000)
        XCTAssertEqual(progress.fraction, 1)
        XCTAssertEqual(progress.detail(loc), sizeOf(1000, 1000), "a time left at the end")
    }

    /// A time left that rounds to no seconds is not shown: "about 0s left" stood beside 1.83 GB of 1.85 GB.
    func testNoTimeLeftUnderASecond() {
        let progress = progress()
        pass(3)
        progress.reached(done: 999, of: 1000)
        XCTAssertEqual(progress.detail(loc), sizeOf(999, 1000))
        progress.reached(done: 750, of: 1000)
        XCTAssertEqual(progress.detail(loc), sizeOf(750, 1000) + left(1))
    }

    /// rar prints a percentage alone, kept between 0 and 100.
    func testRarGivesAPercentage() {
        let progress = progress()
        progress.reached(percent: 42)
        XCTAssertNil(progress.size)
        XCTAssertEqual(progress.detail(loc), loc.t("progress_percent", 42))
        pass(10)
        XCTAssertEqual(progress.detail(loc), loc.t("progress_percent", 42) + left(10 * 0.58 / 0.42))
        progress.reached(percent: 150)
        XCTAssertEqual(progress.fraction, 1)
        progress.reached(percent: -5)
        XCTAssertEqual(progress.fraction, 0)
    }

    /// The time left appears once the operation has run more than 2 s and come 2% or more of the way.
    func testTheTimeLeftsThresholds() {
        let progress = progress()
        progress.reached(done: 50, of: 100)
        pass(2)
        XCTAssertEqual(progress.detail(loc), sizeOf(50, 100), "a time left at 2 s")
        pass(0.5)
        XCTAssertEqual(progress.detail(loc), sizeOf(50, 100) + left(2.5))
        progress.reached(done: 2, of: 100)
        XCTAssertEqual(progress.detail(loc), sizeOf(2, 100) + left(2.5 * 0.98 / 0.02), "no time left at 2%")
        progress.reached(done: 199, of: 10_000)
        XCTAssertEqual(progress.detail(loc), sizeOf(199, 10_000), "a time left under 2%")
    }

    /// Every percentage rar prints reads as printed: 0.29 × 100 is 28.999… in floating point, and the window read 28%.
    func testEveryPercentageRarPrintsReadsAsPrinted() {
        var misread: [Int] = []
        for percent in 0...100 {
            let progress = progress()
            progress.reached(percent: percent)
            if progress.detail(loc) != loc.t("progress_percent", percent) { misread.append(percent) }
        }
        XCTAssertEqual(misread, [])
    }

    /// A percentage is rounded down, so 100% means done, while one that floating point leaves just under a whole one
    /// stays at it.
    func testThePercentageIsRoundedDownWithAMargin() {
        XCTAssertEqual(OperationProgress.percent(0.999), 99)
        XCTAssertEqual(OperationProgress.percent(2_999_999_999.0 / 3_000_000_000), 99)
        XCTAssertEqual(OperationProgress.percent(0.29), 29)
        XCTAssertEqual(OperationProgress.percent(1), 100)
        XCTAssertEqual(OperationProgress.percent(0), 0)
    }

    func testCancelStopsTheOperationOnce() {
        let progress = progress()
        var stopped = 0
        progress.onCancel = { stopped += 1 }
        progress.reached(item: "a.txt")
        progress.cancel()
        progress.cancel()
        XCTAssertEqual(stopped, 1)
        XCTAssertTrue(progress.isCancelling)
        XCTAssertEqual(progress.status(loc), loc.t("progress_cancelling"))
    }

    func testDurationsAreRoundedToTheirUnits() {
        XCTAssertEqual(OperationProgress.duration(59.4, loc), loc.t("duration_seconds", 59))
        XCTAssertEqual(OperationProgress.duration(59.6, loc), loc.t("duration_minutes_seconds", 1, 0))
        XCTAssertEqual(OperationProgress.duration(3599, loc), loc.t("duration_minutes_seconds", 59, 59))
        XCTAssertEqual(OperationProgress.duration(3599.6, loc), loc.t("duration_hours_minutes", 1, 0))
        XCTAssertEqual(OperationProgress.duration(3600 + 125, loc), loc.t("duration_hours_minutes", 1, 2))
    }

    /// The texts are read in the language they are drawn in, so a window open during a switch follows it.
    func testTheTextsFollowTheLanguage() {
        let progress = progress()
        progress.reached(percent: 42)
        let english = (progress.title(loc), progress.status(loc), progress.detail(loc))
        loc.current = .tr
        XCTAssertEqual(progress.title(loc), loc.t("progress_extracting", "a.zip"))
        XCTAssertEqual(progress.status(loc), loc.t("progress_preparing"))
        XCTAssertNotEqual(progress.title(loc), english.0)
        XCTAssertNotEqual(progress.status(loc), english.1)
        XCTAssertNotEqual(progress.detail(loc), english.2)
    }
}
