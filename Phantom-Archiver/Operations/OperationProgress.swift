import Foundation
import Observation

/// @witness OperationProgressTests
/// @witness DockProgressTests
@MainActor
@Observable
final class OperationProgress: HostedModel {
    struct Size: Equatable {
        let done: UInt64
        let total: UInt64
    }

    let action: String
    let archive: String
    let step: String
    private(set) var item: String?
    private(set) var fraction: Double?
    private(set) var size: Size?
    private(set) var log: [String] = []
    private(set) var isCancelling = false
    @ObservationIgnored var onCancel: (() -> Void)?
    @ObservationIgnored private let started: Date
    @ObservationIgnored nonisolated(unsafe) private let now: () -> Date

    nonisolated init(action: String, archive: String, step: String = "", now: @escaping () -> Date = Date.init) {
        self.action = action
        self.archive = archive
        self.step = step
        self.now = now
        started = now()
    }

    /// @witness OperationProgressTests.testEachItemIsShownAndLoggedOnce
    func reached(item: String) {
        self.item = item
        if log.last != item { log.append(item) }
    }

    /// @witness OperationProgressTests.testTheSizeDoneAndTheTimeLeft
    func reached(done: UInt64, of total: UInt64) {
        guard total > 0 else { return }
        size = Size(done: min(done, total), total: total)
        fraction = Double(min(done, total)) / Double(total)
    }

    /// @witness OperationProgressTests.testRarGivesAPercentage
    /// @witness OperationProgressTests.testEveryPercentageRarPrintsReadsAsPrinted
    func reached(percent: Int) {
        fraction = Double(min(100, max(0, percent))) / 100
    }

    /// @witness OperationProgressTests.testCancelStopsTheOperationOnce
    func cancel() {
        guard !isCancelling else { return }
        isCancelling = true
        onCancel?()
    }

    func title(_ loc: LocalizationManager) -> String {
        loc.t(action, (archive as NSString).lastPathComponent) + step
    }

    /// @witness OperationProgressTests.testBeforeAnyProgressItPrepares
    func status(_ loc: LocalizationManager) -> String {
        if isCancelling { return loc.t("progress_cancelling") }
        return item ?? loc.t("progress_preparing")
    }

    /// @witness OperationProgressTests.testTheSizeDoneAndTheTimeLeft
    /// @witness OperationProgressTests.testTheTimeLeftsThresholds
    /// @witness OperationProgressTests.testNoTimeLeftUnderASecond
    /// @witness OperationProgressTests.testDurationsAreRoundedToTheirUnits
    func detail(_ loc: LocalizationManager) -> String {
        guard let fraction else { return "" }
        var text = size.map { loc.t("progress_size_of", Fmt.size(Int64($0.done)), Fmt.size(Int64($0.total))) }
            ?? loc.t("progress_percent", Self.percent(fraction))
        let elapsed = now().timeIntervalSince(started)
        guard fraction >= 0.02, elapsed > 2 else { return text }
        let left = elapsed * (1 - fraction) / fraction
        if left.rounded() >= 1 { text += " · " + loc.t("progress_left", Self.duration(left, loc)) }
        return text
    }

    /// @witness OperationProgressTests.testThePercentageIsRoundedDownWithAMargin
    /// @witness DockProgressTests.testEveryPercentageRarPrintsPutsTheBarThere
    static func percent(_ fraction: Double) -> Int {
        Int((fraction * 100 + 1e-9).rounded(.down))
    }

    static func duration(_ interval: TimeInterval, _ loc: LocalizationManager) -> String {
        let seconds = Int(interval.rounded())
        if seconds < 60 { return loc.t("duration_seconds", seconds) }
        if seconds < 3600 { return loc.t("duration_minutes_seconds", seconds / 60, seconds % 60) }
        return loc.t("duration_hours_minutes", seconds / 3600, (seconds % 3600) / 60)
    }
}
