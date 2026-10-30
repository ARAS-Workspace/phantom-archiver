import AppKit
import Observation

/// @witness DockProgressTests
@MainActor
enum DockProgress {
    struct State: Equatable {
        let fraction: Double
        let operations: Int

        var badge: String? { operations > 1 ? String(operations) : nil }
    }

    @Observable
    final class Running {
        fileprivate(set) var operations: [OperationProgress] = []
    }

    static let running = Running()
    static var tile: any DockTileDrawing = UnseenWindows.isOn ? NoDockTile() : AppDockTile()
    private static var shown: State?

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

    private static func follow() {
        let state = withObservationTracking { Self.state(of: running.operations) } onChange: {
            DispatchQueue.main.async { MainActor.assumeIsolated { follow() } }
        }
        guard state != shown else { return }
        shown = state
        tile.draw(state)
    }
}

@MainActor
protocol DockTileDrawing {
    func draw(_ state: DockProgress.State?)
}

/// @witness DockProgressTests.testTheTestRunDrawsNothingOnTheDock
struct NoDockTile: DockTileDrawing {
    func draw(_ state: DockProgress.State?) {}
}
