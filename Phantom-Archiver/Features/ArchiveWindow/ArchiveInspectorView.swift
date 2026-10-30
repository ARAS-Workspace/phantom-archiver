import AppKit
import SwiftUI

/// @witness ArchiveWindowViewTests.testInfoOpensAndClosesThePanel
/// @witness PreviewCatalogTests.testEveryEntryDrawsInBothLanguagesAndSchemesAndFollowsASwitch
struct ArchiveInspectorView: View {
    @Environment(LocalizationManager.self) private var loc
    let model: ArchiveWindowModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Image(nsImage: ProgressWindow.icon(ofType: ((model.title ?? "") as NSString).pathExtension))
                    .resizable()
                    .frame(width: 64, height: 64)
                    .accessibilityHidden(true)
                Text(model.title ?? "")
                    .font(.headline)
                    .lineLimit(3)
                rows(model.archiveRows(loc))
                if let facts = model.selectionFacts(loc) {
                    Divider()
                    Text(facts.title)
                        .font(.headline)
                        .lineLimit(3)
                    rows(facts.rows)
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func rows(_ rows: [ArchiveWindowModel.InspectorRow]) -> some View {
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
