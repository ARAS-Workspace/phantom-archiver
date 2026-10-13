import Foundation
import Observation

/// What an operation shows while it runs: its title and archive, the item it is on, how far it has come and how long it
/// has left, and the items it has done, for the progress window to draw. The 7-Zip library counts bytes, so its
/// operations know their size; rar prints only a percentage. The texts are read in the language they are drawn in, so
/// an open window follows a switch. The clock is given, so that the times can be tested.
@MainActor
@Observable
final class OperationProgress: HostedModel {
    struct Size: Equatable {
        let done: UInt64
        let total: UInt64
    }

    /// The key of the title's text, which takes the archive's name: "progress_extracting" reads "Extracting: a.zip".
    let action: String
    /// The archive the operation reads or makes, whose name the title carries and whose icon the window shows
    let archive: String
    /// The step the operation is on, when it takes more than one: " (1/2)"
    let step: String
    private(set) var item: String?
    /// How far the operation has come, from 0 to 1; nil until it says
    private(set) var fraction: Double?
    /// What the operation has done and has to do, when the engine counts bytes
    private(set) var size: Size?
    /// The items done, each once, in order
    private(set) var log: [String] = []
    private(set) var isCancelling = false
    @ObservationIgnored var onCancel: (() -> Void)?
    @ObservationIgnored private let started: Date
    /// Set once, by the nonisolated init, and read on the main actor alone
    @ObservationIgnored nonisolated(unsafe) private let now: () -> Date

    /// Nonisolated, so that an operation can be described wherever it is set up.
    nonisolated init(action: String, archive: String, step: String = "", now: @escaping () -> Date = Date.init) {
        self.action = action
        self.archive = archive
        self.step = step
        self.now = now
        started = now()
    }

    func reached(item: String) {
        self.item = item
        if log.last != item { log.append(item) }
    }

    /// The bytes done out of the total, as the 7-Zip library counts them; a total of 0 says nothing.
    func reached(done: UInt64, of total: UInt64) {
        guard total > 0 else { return }
        size = Size(done: min(done, total), total: total)
        fraction = Double(min(done, total)) / Double(total)
    }

    /// The percentage rar prints.
    func reached(percent: Int) {
        fraction = Double(min(100, max(0, percent))) / 100
    }

    /// Stops the operation once, however often it is asked.
    func cancel() {
        guard !isCancelling else { return }
        isCancelling = true
        onCancel?()
    }

    func title(_ loc: LocalizationManager) -> String {
        loc.t(action, (archive as NSString).lastPathComponent) + step
    }

    /// The line under the title: "Cancelling…" once cancelled, the item the operation is on, "Preparing…" before it
    /// reaches one.
    func status(_ loc: LocalizationManager) -> String {
        if isCancelling { return loc.t("progress_cancelling") }
        return item ?? loc.t("progress_preparing")
    }

    /// The size done of the total, or the percentage where the size is unknown, and the time left once the operation
    /// has run 2 s and come 2% of the way, while it is a second or more: "1.2 GB of 2.9 GB · about 1m 5s left". Empty
    /// before it says how far it is.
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

    /// The whole percentage `fraction` has reached, never rounded up: 99.9% is 99. The margin keeps a percentage that
    /// floating point leaves just under a whole one, as 0.29 × 100 = 28.999…, at that whole one.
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
