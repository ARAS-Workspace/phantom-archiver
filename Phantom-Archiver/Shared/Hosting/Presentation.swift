import AppKit

/// How a hosted window comes up.
enum Presentation {
    /// A window of its own, centred.
    case window
    /// A sheet on `on`.
    case sheet(on: NSWindow)
    /// After `delay`: a sheet on `host` when it is up, a window otherwise; never, if it is dismissed first. What the
    /// progress window does, so that an operation that finishes at once shows nothing.
    case delayed(TimeInterval, host: NSWindow?)
}
