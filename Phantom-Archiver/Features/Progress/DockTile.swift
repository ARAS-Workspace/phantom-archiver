import AppKit
import SwiftUI

/// The app's Dock icon with the bar over it while operations run, and their number on the badge when there are more
/// than one; the plain icon when none is.
@MainActor
final class AppDockTile: DockTileDrawing {
    private let host = NSHostingView(rootView: DockTileView(fraction: nil))

    func draw(_ state: DockProgress.State?) {
        let tile = NSApp.dockTile
        if let state {
            host.rootView = DockTileView(fraction: state.fraction)
            host.frame = CGRect(origin: .zero, size: tile.size)
            tile.contentView = host
            tile.badgeLabel = state.badge
        } else {
            tile.contentView = nil
            tile.badgeLabel = nil
        }
        tile.display()
    }
}

/// The icon with a bar across its lower part, empty until the operations say how far they are.
struct DockTileView: View {
    let fraction: Double?

    var body: some View {
        GeometryReader { geometry in
            let side = min(geometry.size.width, geometry.size.height)
            ZStack(alignment: .bottom) {
                Image(nsImage: NSApp.applicationIconImage ?? NSImage()).resizable()
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.black.opacity(0.55))
                    GeometryReader { bar in
                        if let fraction, fraction > 0 {
                            Capsule().fill(Color.white).frame(width: max(bar.size.height, bar.size.width * fraction))
                        }
                    }
                    .padding(side * 0.02)
                }
                .overlay(Capsule().stroke(Color.white.opacity(0.85), lineWidth: side * 0.012))
                .frame(height: side * 0.117)
                .padding(.horizontal, side * 0.1875)
                .padding(.bottom, side * 0.172)
            }
            .frame(width: side, height: side)
        }
    }
}

// MARK: - Previews

#if DEBUG
#Preview("Dock tile — Light") { PreviewCatalog.preview("Dock tile", .light) }
#Preview("Dock tile — Dark") { PreviewCatalog.preview("Dock tile", .dark) }
#Preview("Dock tile — Turkish") { PreviewCatalog.preview("Dock tile", .turkish) }
#Preview("Dock tile preparing — Light") { PreviewCatalog.preview("Dock tile preparing", .light) }
#Preview("Dock tile preparing — Dark") { PreviewCatalog.preview("Dock tile preparing", .dark) }
#Preview("Dock tile preparing — Turkish") { PreviewCatalog.preview("Dock tile preparing", .turkish) }
#endif
