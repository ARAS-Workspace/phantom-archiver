import AppKit

/// @witness ArchiveWindowTests.testTheWindowReachesTheAppOnlyThroughItsRouter
protocol WindowRouter: AnyObject {
    func openOrCreate(_ paths: [String], reuse: ArchiveWindow?, host: NSWindow?)
    func openChosen(reuse: ArchiveWindow?)
    func compressChosen(host: NSWindow?, reuse: ArchiveWindow?)
    func openNested(_ path: String, from origin: ArchiveWindowModel.Origin, copy: String)
    func window(for origin: ArchiveWindowModel.Origin) -> ArchiveWindow?
    func closed(_ archive: ArchiveWindow)
}
