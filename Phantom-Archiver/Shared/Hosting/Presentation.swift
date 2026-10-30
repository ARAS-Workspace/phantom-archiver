import AppKit

/// @witness HostWindowTests.testASheetGoesOnItsHostAndComesOff
/// @witness HostWindowTests.testADelayedWindowShowsOnceTheDelayPasses
enum Presentation {
    case window
    case sheet(on: NSWindow)
    case delayed(TimeInterval, host: NSWindow?)
}
