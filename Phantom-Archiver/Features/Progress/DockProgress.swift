import AppKit
import Observation

/// The operations under way on the app's Dock icon: one bar for all of them, with their number on the badge when there
/// are more than one. The bar shows the bytes done of the bytes to do of the operations that count bytes; while none
/// does, as rar does not, the mean of the fractions reported. An operation that has reported nothing yet waits, so a
/// new one does not throw the bar back. A test run leaves the Dock alone.
@MainActor
enum DockProgress {
    struct State: Equatable {
        /// Rounded down to a hundredth, as the window reads it: the bar is full only once all is done, and the Dock is
        /// drawn again only when it moves
        let fraction: Double
        let operations: Int

        /// The badge's text: their number while there is more than one
        var badge: String? { operations > 1 ? String(operations) : nil }
    }

    /// The operations under way, observed with what each has done.
    @Observable
    final class Running {
        fileprivate(set) var operations: [OperationProgress] = []
    }

    static let running = Running()
    /// What draws on the Dock; nothing in a test run.
    static var tile: any DockTileDrawing = UnseenWindows.isOn ? NoDockTile() : AppDockTile()
    private static var shown: State?

    /// Follows the operations from the app's launch; the Dock is drawn once one starts.
    static func start() {
        follow()
    }

    static func track(_ progress: OperationProgress) {
        running.operations.append(progress)
    }

    static func untrack(_ progress: OperationProgress) {
        running.operations.removeAll { $0 === progress }
    }

    static func state(of operations: [OperationProgress]) -> State? {
        guard !operations.isEmpty else { return nil }
        let sizes = operations.compactMap(\.size)
        let fraction: Double
        if !sizes.isEmpty {
            fraction = Double(sizes.reduce(0) { $0 + $1.done }) / Double(sizes.reduce(0) { $0 + $1.total })
        } else {
            let reported = operations.compactMap(\.fraction)
            fraction = reported.isEmpty ? 0 : reported.reduce(0, +) / Double(reported.count)
        }
        return State(fraction: Double(OperationProgress.percent(fraction)) / 100, operations: operations.count)
    }

    /// Draws the state, and again whenever it changes: an operation moving, starting or ending.
    private static func follow() {
        let state = withObservationTracking { Self.state(of: running.operations) } onChange: {
            DispatchQueue.main.async { MainActor.assumeIsolated { follow() } }
        }
        guard state != shown else { return }
        shown = state
        tile.draw(state)
    }
}

/// What shows the operations' progress on the Dock; nil when none is under way.
@MainActor
protocol DockTileDrawing {
    func draw(_ state: DockProgress.State?)
}

/// The Dock left alone, as in a test run.
struct NoDockTile: DockTileDrawing {
    func draw(_ state: DockProgress.State?) {}
}
