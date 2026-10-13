import Foundation
import Observation

/// What an operation shows while it runs: its title and archive, the item it is on, how far it has come and how long it
/// has left, and the items it has done, for the progress window to draw. The 7-Zip library counts bytes, so its
/// operations know their size; rar prints only a percentage. The clock is given, so that the times can be tested.
@MainActor
@Observable
final class OperationProgress {
    struct Size: Equatable {
        let done: UInt64
        let total: UInt64
    }

    let title: String
    /// The archive the operation reads or makes, whose icon the window shows
    let archive: String?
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
    @ObservationIgnored private let now: () -> Date

    init(title: String, archive: String? = nil, now: @escaping () -> Date = Date.init) {
        self.title = title
        self.archive = archive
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

    /// The line under the title: "Cancelling…" once cancelled, the item the operation is on, "Preparing…" before it
    /// reaches one.
    var status: String {
        if isCancelling { return loc.t("progress_cancelling") }
        return item ?? loc.t("progress_preparing")
    }

    /// The size done of the total, or the percentage where the size is unknown, and the time left once the operation
    /// has run 2 s and come 2% of the way: "1.2 GB of 2.9 GB · about 1m 5s left". Empty before it says how far it is.
    var detail: String {
        guard let fraction else { return "" }
        var text = size.map { loc.t("progress_size_of", Fmt.size(Int64($0.done)), Fmt.size(Int64($0.total))) }
            ?? loc.t("progress_percent", Int(fraction * 100))
        let elapsed = now().timeIntervalSince(started)
        if fraction >= 0.02, fraction < 1, elapsed > 2 {
            text += " · " + loc.t("progress_left", Self.duration(elapsed * (1 - fraction) / fraction))
        }
        return text
    }

    static func duration(_ interval: TimeInterval) -> String {
        let seconds = Int(interval.rounded())
        if seconds < 60 { return loc.t("duration_seconds", seconds) }
        if seconds < 3600 { return loc.t("duration_minutes_seconds", seconds / 60, seconds % 60) }
        return loc.t("duration_hours_minutes", seconds / 3600, (seconds % 3600) / 60)
    }
}
