import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// @witness ArchiveWindowViewTests.testThePreviewButtonOpensAndClosesThePanel
/// @witness ArchiveWindowViewTests.testThePanelsButtonsExtractItsSubject
/// @witness PreviewCatalogTests.testEveryEntryDrawsInBothLanguagesAndSchemesAndFollowsASwitch
struct ArchivePreviewView: View {
    @Environment(LocalizationManager.self) private var loc
    let archive: ArchiveWindow

    private static let iconSide: CGFloat = 64

    private static let titles: [Command: String] = [
        .extractHere: "action_extract_here", .extractTo: "action_extract_to",
        .extractSelectedHere: "action_extract_selected_here", .extractSelectedTo: "action_extract_selected_to",
    ]

    var body: some View {
        if let preview = archive.model.preview(loc) {
            VStack(spacing: 0) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        FixedImage(image: Self.image(preview.icon), scaling: .scaleProportionallyUpOrDown, side: Self.iconSide)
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
        case let .archive(name), let .file(name): SystemIcons.icon(ofType: (name as NSString).pathExtension, side: iconSide)
        case .folder: SystemIcons.icon(for: .folder, side: iconSide)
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
