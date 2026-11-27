import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// @witness ArchiveWindowViewTests.testInfoOpensAndClosesThePanel
/// @witness ArchiveWindowViewTests.testThePanelsButtonsExtractItsSubject
/// @witness PreviewCatalogTests.testEveryEntryDrawsInBothLanguagesAndSchemesAndFollowsASwitch
struct ArchivePreviewView: View {
    @Environment(LocalizationManager.self) private var loc
    let archive: ArchiveWindow

    private static let titles: [Command: String] = [
        .extractHere: "action_extract_here", .extractTo: "action_extract_to",
        .extractSelectedHere: "action_extract_selected_here", .extractSelectedTo: "action_extract_selected_to",
    ]

    var body: some View {
        if let preview = archive.model.preview(loc) {
            VStack(spacing: 0) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        IconView(image: Self.image(preview.icon))
                            .accessibilityHidden(true)
                        Text(preview.title)
                            .font(.headline)
                            .lineLimit(3)
                        rows(preview.rows)
                    }
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                if !preview.extracts.isEmpty {
                    Divider()
                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(preview.extracts, id: \.self) { command in
                            Button(loc.t(Self.titles[command] ?? "")) { MainLoop.later { archive.perform(command) } }
                        }
                    }
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
    }

    private static func image(_ icon: ArchiveWindowModel.PreviewIcon) -> NSImage {
        switch icon {
        case let .archive(name), let .file(name): SystemIcons.icon(ofType: (name as NSString).pathExtension, side: IconView.side)
        case .folder: SystemIcons.icon(for: .folder, side: IconView.side)
        case .several: NSImage(named: NSImage.multipleDocumentsName) ?? NSImage()
        }
    }

    private func rows(_ rows: [ArchiveWindowModel.PreviewRow]) -> some View {
        Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 10, verticalSpacing: 5) {
            ForEach(rows.indices, id: \.self) { index in
                GridRow {
                    Text(rows[index].label)
                        .foregroundStyle(.secondary)
                    Text(rows[index].value)
                        .textSelection(.enabled)
                }
            }
        }
        .font(.callout)
    }
}

private struct IconView: NSViewRepresentable {
    static let side: CGFloat = 64
    let image: NSImage

    func makeNSView(context: Context) -> NSImageView {
        let view = NSImageView(image: image)
        view.imageScaling = .scaleProportionallyUpOrDown
        return view
    }

    func updateNSView(_ view: NSImageView, context: Context) {
        view.image = image
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView: NSImageView, context: Context) -> CGSize? {
        CGSize(width: Self.side, height: Self.side)
    }
}
