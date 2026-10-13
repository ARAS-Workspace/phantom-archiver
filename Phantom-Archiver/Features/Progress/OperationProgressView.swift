import AppKit
import SwiftUI

/// The progress window's content, laid out as Finder's copy window: the archive's icon beside the title, the item the
/// operation is on, the bar with the stop button that Esc also presses, the size or percentage with the time left, and
/// the items done behind Details, closed at first.
struct OperationProgressView: View {
    @Environment(LocalizationManager.self) private var loc
    let model: OperationProgress
    let icon: NSImage
    @State private var showsDetails: Bool

    init(model: OperationProgress, icon: NSImage, showsDetails: Bool = false) {
        self.model = model
        self.icon = icon
        _showsDetails = State(initialValue: showsDetails)
    }

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            Image(nsImage: icon).resizable().frame(width: 48, height: 48)
            VStack(alignment: .leading, spacing: 6) {
                Text(verbatim: model.title(loc)).font(.headline).lineLimit(1).truncationMode(.middle)
                // The head gives way, so that the item's own name stays in sight
                Text(verbatim: model.status(loc)).font(.callout).foregroundStyle(.secondary).lineLimit(1).truncationMode(.head)
                HStack(spacing: 8) {
                    PlainBar(fraction: model.fraction)
                    Button(action: model.cancel) {
                        Image(systemName: "xmark.circle.fill").font(.system(size: 15)).foregroundStyle(.secondary)
                    }
                    .buttonStyle(.borderless)
                    .keyboardShortcut(.cancelAction)
                    .disabled(model.isCancelling)
                    .help(loc.t("progress_stop"))
                    .accessibilityLabel(loc.t("progress_stop"))
                }
                // A blank line until the operation says how far it is, so that the window keeps its height
                Text(verbatim: model.detail(loc).isEmpty ? " " : model.detail(loc))
                    .font(.callout.monospacedDigit()).foregroundStyle(.secondary).lineLimit(1)
                DisclosureGroup(isExpanded: $showsDetails) { ItemLog(items: model.log) } label: {
                    Text(loc.t("progress_details")).font(.callout)
                }
                .padding(.top, 2)
            }
        }
        .padding(20)
        .frame(width: 460)
    }
}

/// A bar without animation, which shows a new fraction at once and stays empty until there is one.
private struct PlainBar: View {
    let fraction: Double?

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .leading) {
                Capsule().fill(Color(nsColor: .quaternaryLabelColor))
                if let fraction, fraction > 0 {
                    Capsule().fill(Color.accentColor).frame(width: max(geometry.size.height, geometry.size.width * fraction))
                }
            }
        }
        .frame(height: 6)
    }
}

/// The items done, from the top of the box while they fit in it, and the last in sight once they do not.
struct ItemLog: View {
    let items: [String]

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                ForEach(items.indices, id: \.self) { Text(verbatim: items[$0]) }
            }
            .font(.system(size: 11, design: .monospaced))
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(6)
        }
        .defaultScrollAnchor(.bottom)
        .defaultScrollAnchor(.top, for: .alignment)
        .frame(height: 110)
        .background(Color(nsColor: .textBackgroundColor))
        .overlay(RoundedRectangle(cornerRadius: 4).stroke(Color(nsColor: .separatorColor)))
    }
}

// MARK: - Previews

#if DEBUG
#Preview("Progress 7-Zip — Light") { PreviewCatalog.preview("Progress 7-Zip", .light) }
#Preview("Progress 7-Zip — Dark") { PreviewCatalog.preview("Progress 7-Zip", .dark) }
#Preview("Progress 7-Zip — Turkish") { PreviewCatalog.preview("Progress 7-Zip", .turkish) }
#Preview("Progress rar — Light") { PreviewCatalog.preview("Progress rar", .light) }
#Preview("Progress rar — Dark") { PreviewCatalog.preview("Progress rar", .dark) }
#Preview("Progress rar — Turkish") { PreviewCatalog.preview("Progress rar", .turkish) }
#Preview("Progress preparing — Light") { PreviewCatalog.preview("Progress preparing", .light) }
#Preview("Progress preparing — Dark") { PreviewCatalog.preview("Progress preparing", .dark) }
#Preview("Progress preparing — Turkish") { PreviewCatalog.preview("Progress preparing", .turkish) }
#Preview("Progress cancelling — Light") { PreviewCatalog.preview("Progress cancelling", .light) }
#Preview("Progress cancelling — Dark") { PreviewCatalog.preview("Progress cancelling", .dark) }
#Preview("Progress cancelling — Turkish") { PreviewCatalog.preview("Progress cancelling", .turkish) }
#Preview("Progress details — Light") { PreviewCatalog.preview("Progress details", .light) }
#Preview("Progress details — Dark") { PreviewCatalog.preview("Progress details", .dark) }
#Preview("Progress details — Turkish") { PreviewCatalog.preview("Progress details", .turkish) }
#endif
