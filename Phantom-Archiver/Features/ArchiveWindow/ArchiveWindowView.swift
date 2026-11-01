import AppKit
import SwiftUI

/// @witness ArchiveWindowViewTests.testTheWindowKeepsRoomForTheListAndThePanel
/// @witness PreviewCatalogTests.testEveryEntryDrawsInBothLanguagesAndSchemesAndFollowsASwitch
struct ArchiveWindowView: View {
    @Environment(LocalizationManager.self) private var loc
    let archive: ArchiveWindow

    static let listMinimum = CGSize(width: 560, height: 300)
    static let panelWidth: CGFloat = 260
    static let previewWidths: ClosedRange<CGFloat> = 200...600

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                content
                    .frame(minWidth: Self.listMinimum.width, maxWidth: .infinity, minHeight: Self.listMinimum.height, maxHeight: .infinity)
                if archive.showsPreview {
                    Divider()
                    ArchivePreviewView(archive: archive)
                        .frame(width: archive.previewWidth)
                        .overlay(alignment: .leading) { PreviewHandle(archive: archive) }
                }
            }
            Divider()
            ArchiveStatusBar(archive: archive)
        }
    }

    @ViewBuilder private var content: some View {
        if archive.model.info == nil {
            ArchiveEmptyView(archive: archive)
        } else {
            ArchiveList(controller: archive.list, localization: loc)
                .overlay {
                    if archive.model.filtered?.isEmpty == true {
                        Text(loc.t("search_no_matches", archive.model.filterText))
                            .font(.system(size: 15))
                            .foregroundStyle(.secondary)
                    }
                }
        }
    }
}

private struct PreviewHandle: View {
    let archive: ArchiveWindow
    @State private var start: CGFloat?

    var body: some View {
        Color.clear
            .frame(width: 6)
            .contentShape(Rectangle())
            .pointerStyle(.columnResize)
            .gesture(DragGesture(minimumDistance: 1, coordinateSpace: .global)
                .onChanged { drag in
                    let from = start ?? archive.previewWidth
                    start = from
                    archive.resizePreview(to: from - drag.translation.width)
                }
                .onEnded { _ in
                    start = nil
                    archive.keepPreviewWidth()
                })
    }
}

/// @witness ArchiveWindowViewTests.testThePathBarStandsBesideTheStatus
/// @witness ArchiveWindowViewTests.testTheStatusLineAndASearchThatFindsNothing
private struct ArchiveStatusBar: View {
    @Environment(LocalizationManager.self) private var loc
    let archive: ArchiveWindow

    var body: some View {
        HStack(spacing: 12) {
            if archive.model.info != nil {
                ArchivePathBar(archive: archive)
                Spacer(minLength: 0)
            }
            Text(archive.model.status(loc))
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .truncationMode(.middle)
                .layoutPriority(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 10)
        .frame(height: 24)
        .background(.bar)
    }
}

/// @witness ArchiveWindowViewTests.testThePathBarGoesWhereItIsPressed
private struct ArchivePathBar: View {
    @Environment(LocalizationManager.self) private var loc
    let archive: ArchiveWindow

    var body: some View {
        let nodes = archive.model.pathNodes
        HStack(spacing: 2) {
            ForEach(nodes, id: \.self) { node in
                if node !== nodes.first {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(.tertiary)
                        .accessibilityHidden(true)
                }
                component(node)
            }
        }
        .controlSize(.small)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(loc.t("path_bar"))
    }

    @ViewBuilder private func component(_ node: Node) -> some View {
        let top = node.parent == nil
        let name = top ? archive.model.title ?? "" : node.name
        let label = Label {
            Text(name).lineLimit(1).truncationMode(.middle)
        } icon: {
            PathIcon(icon: top ? TypeIcon.icon(named: name) : TypeIcon.icon(for: node))
        }
        .font(.system(size: 11))
        .help(top ? archive.model.archivePath ?? name : node.path)
        if node.isDir {
            Button { archive.enter(node) } label: { label.foregroundStyle(.primary) }
                .buttonStyle(.accessoryBar)
        } else {
            label.padding(.horizontal, 4)
        }
    }
}

private struct PathIcon: NSViewRepresentable {
    let icon: (image: NSImage, tint: NSColor?)

    func makeNSView(context: Context) -> NSImageView {
        let view = NSImageView(image: icon.image)
        view.contentTintColor = icon.tint
        return view
    }

    func updateNSView(_ view: NSImageView, context: Context) {}

    func sizeThatFits(_ proposal: ProposedViewSize, nsView: NSImageView, context: Context) -> CGSize? {
        CGSize(width: 16, height: 16)
    }
}

/// @witness ArchiveWindowViewTests.testTheEmptyWindowOffersOpenAndNew
private struct ArchiveEmptyView: View {
    @Environment(LocalizationManager.self) private var loc
    let archive: ArchiveWindow

    var body: some View {
        VStack(spacing: 18) {
            Image(systemName: "archivebox")
                .font(.system(size: 44, weight: .light))
                .foregroundStyle(.tertiary)
                .accessibilityHidden(true)
            Text(loc.t("window_empty_hint"))
                .font(.system(size: 15))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 420)
            HStack(spacing: 12) {
                Button(loc.t("action_open_archive")) { MainLoop.later { archive.perform(.openArchive) } }
                Button(loc.t("window_empty_new_archive")) { MainLoop.later { archive.perform(.newArchive) } }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contentShape(Rectangle())
        .dropDestination(for: URL.self) { urls, _ in
            archive.handleDrop(urls)
            return !urls.isEmpty
        }
    }
}

/// @witness ArchiveWindowViewTests.testTheListFollowsTheWindowsLanguage
private struct ArchiveList: NSViewControllerRepresentable {
    let controller: ArchiveOutlineController
    let localization: LocalizationManager

    func makeNSViewController(context: Context) -> ArchiveOutlineController { controller }

    func updateNSViewController(_ controller: ArchiveOutlineController, context: Context) {
        controller.applyLanguage(localization)
    }
}

#if DEBUG
#Preview("Archive window empty — Light") { PreviewCatalog.preview("Archive window empty", .light) }
#Preview("Archive window empty — Dark") { PreviewCatalog.preview("Archive window empty", .dark) }
#Preview("Archive window empty — Turkish") { PreviewCatalog.preview("Archive window empty", .turkish) }
#Preview("Archive window — Light") { PreviewCatalog.preview("Archive window", .light) }
#Preview("Archive window — Dark") { PreviewCatalog.preview("Archive window", .dark) }
#Preview("Archive window — Turkish") { PreviewCatalog.preview("Archive window", .turkish) }
#Preview("Archive window no matches — Light") { PreviewCatalog.preview("Archive window no matches", .light) }
#Preview("Archive window no matches — Dark") { PreviewCatalog.preview("Archive window no matches", .dark) }
#Preview("Archive window no matches — Turkish") { PreviewCatalog.preview("Archive window no matches", .turkish) }
#Preview("Archive window preview — Light") { PreviewCatalog.preview("Archive window preview", .light) }
#Preview("Archive window preview — Dark") { PreviewCatalog.preview("Archive window preview", .dark) }
#Preview("Archive window preview — Turkish") { PreviewCatalog.preview("Archive window preview", .turkish) }
#Preview("Archive window preview of the archive — Light") { PreviewCatalog.preview("Archive window preview of the archive", .light) }
#Preview("Archive window preview of the archive — Dark") { PreviewCatalog.preview("Archive window preview of the archive", .dark) }
#Preview("Archive window preview of the archive — Turkish") { PreviewCatalog.preview("Archive window preview of the archive", .turkish) }
#Preview("Archive window inside a folder — Light") { PreviewCatalog.preview("Archive window inside a folder", .light) }
#Preview("Archive window inside a folder — Dark") { PreviewCatalog.preview("Archive window inside a folder", .dark) }
#Preview("Archive window inside a folder — Turkish") { PreviewCatalog.preview("Archive window inside a folder", .turkish) }
#endif
