import Foundation

/// The operations under way, each counted from its start until the caller has handled its result, whether its progress
/// window is up or not: the questions the app asks on its own wait for them (Dialogs.isBusy). A step an operation takes
/// after its job has ended, such as an extraction carrying the quarantine over, counts as one of its own.
enum OperationCenter {
    private(set) static var running = 0

    /// Counts an operation until the end it returns is called; calling that end again does nothing.
    static func begin() -> () -> Void {
        running += 1
        var ended = false
        return {
            guard !ended else { return }
            ended = true
            running -= 1
        }
    }
}
