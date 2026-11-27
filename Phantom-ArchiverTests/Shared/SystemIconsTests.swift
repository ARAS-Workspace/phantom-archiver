import XCTest
import UniformTypeIdentifiers
@testable import PhantomArchiver

/// A type's system icon is drawn once for each size the app shows it at (16 pt in the list and the path bar, 32 in the
/// progress window, 64 in the preview panel), into a bitmap at 1x and one at 2x, and the app draws those from then on.
/// The system's own image holds the icon at many sizes and scales and picks one each time it is drawn (a 64 pt icon
/// at 1x from its 32 pt design at 2x, though it holds a 128 pt one); under load the same image drew a HEIC document
/// with its "HEIC" label in one archive window of the preview catalog and without it in the same window drawn again,
/// and the progress window's ZIP icon the same way. Keeping the system's image for each type did not stop it.
@MainActor
final class SystemIconsTests: XCTestCase {
    private let sides: [CGFloat] = [16, 32, 64]

    /// The icon drawn into a bitmap of `side` points at `scale`.
    private func pixels(_ image: NSImage, side: CGFloat, scale: CGFloat) throws -> Data {
        let rep = try XCTUnwrap(NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(side * scale), pixelsHigh: Int(side * scale),
                                                 bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                                 colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
        rep.size = NSSize(width: side, height: side)
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        image.draw(in: NSRect(x: 0, y: 0, width: side, height: side))
        return Data(bytes: try XCTUnwrap(rep.bitmapData), count: rep.bytesPerRow * rep.pixelsHigh)
    }

    func testATypesIconIsTakenOnceForEachSize() {
        XCTAssertTrue(SystemIcons.icon(ofType: "heic", side: 64) === SystemIcons.icon(ofType: "heic", side: 64))
        XCTAssertTrue(SystemIcons.icon(for: .folder, side: 16) === SystemIcons.icon(for: .folder, side: 16))
        XCTAssertFalse(SystemIcons.icon(ofType: "heic", side: 64) === SystemIcons.icon(ofType: "zip", side: 64))
        XCTAssertFalse(SystemIcons.icon(for: .folder, side: 16) === SystemIcons.icon(for: .folder, side: 64))
    }

    /// The icon is two bitmaps of its size, one at 1x and one at 2x, and nothing the system draws again.
    func testATypesIconIsABitmapOfItsSize() {
        for side in sides {
            let icon = SystemIcons.icon(ofType: "heic", side: side)
            XCTAssertEqual(icon.size, NSSize(width: side, height: side))
            XCTAssertTrue(icon.representations.allSatisfy { $0 is NSBitmapImageRep }, "\(side): \(icon.representations)")
            XCTAssertEqual(icon.representations.map(\.pixelsWide), [Int(side), Int(side * 2)], "\(side)")
            XCTAssertEqual(icon.representations.map(\.size), [icon.size, icon.size], "\(side)")
        }
    }

    /// Drawn at its size, the icon is its bitmap of that scale pixel for pixel, never the other one scaled.
    func testTheIconDrawsTheBitmapOfTheScaleItIsDrawnAt() throws {
        for side in sides {
            let icon = SystemIcons.icon(ofType: "heic", side: side)
            for rep in icon.representations {
                let alone = NSImage(size: icon.size)
                alone.addRepresentation(rep)
                let scale = CGFloat(rep.pixelsWide) / side
                XCTAssertEqual(try pixels(icon, side: side, scale: scale), try pixels(alone, side: side, scale: scale),
                               "\(side) at \(scale)x")
            }
        }
    }

    /// The bitmaps hold the type's icon: a HEIC document's is not a folder's, and neither is empty.
    func testTheBitmapsHoldTheTypesIcon() throws {
        for side in sides {
            for scale in [1.0, 2.0] {
                let document = try pixels(SystemIcons.icon(ofType: "heic", side: side), side: side, scale: scale)
                let folder = try pixels(SystemIcons.icon(for: .folder, side: side), side: side, scale: scale)
                XCTAssertNotEqual(document, folder, "\(side) at \(scale)x")
                for drawn in [document, folder] {
                    XCTAssertTrue(drawn.enumerated().contains { $0.offset % 4 == 3 && $0.element > 0 }, "\(side) at \(scale)x: empty")
                }
            }
        }
    }

    /// Every type icon the app draws comes through SystemIcons: no other source asks the system for one. A file's own
    /// icon (icon(forFile:)) is the file's and is asked for as it is.
    func testOnlySystemIconsAsksForATypesIcon() throws {
        let files = try XCTUnwrap(FileManager.default.enumerator(at: Repository.sources, includingPropertiesForKeys: nil))
        var found: [String] = []
        for case let url as URL in files where url.pathExtension == "swift" && url.lastPathComponent != "SystemIcons.swift" {
            let lines = try String(contentsOf: url, encoding: .utf8).components(separatedBy: "\n")
            for (index, line) in lines.enumerated() where line.contains("NSWorkspace.shared.icon(for:") {
                found.append("\(url.lastPathComponent):\(index + 1)")
            }
        }
        XCTAssertEqual(found, [], "a type icon is asked for outside SystemIcons")
    }
}
