import AppKit
import SwiftUI

/// @witness ArchiveWindowViewTests.testThePreviewButtonOpensAndClosesThePanel
/// @witness ArchiveWindowViewTests.testThePathBarGoesWhereItIsPressed
struct FixedImage: NSViewRepresentable {
    let image: NSImage
    var tint: NSColor?
    var scaling: NSImageScaling = .scaleProportionallyDown
    let side: CGFloat

    func makeNSView(context: Context) -> NSImageView {
        let view = NSImageView(image: image)
        view.imageScaling = scaling
        view.contentTintColor = tint
        return view
    }

    func updateNSView(_ view: NSImageView, context: Context) {
        view.image = image
        view.contentTintColor = tint
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView: NSImageView, context: Context) -> CGSize? {
        CGSize(width: side, height: side)
    }
}
