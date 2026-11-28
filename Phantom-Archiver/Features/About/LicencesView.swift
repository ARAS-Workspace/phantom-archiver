import SwiftUI

/// @witness LicencesTests.testTheChosenTextReachesTheScreen
/// @witness LicencesTests.testTheMenuFollowsALiveLanguageSwitch
/// @witness PreviewCatalogTests.testEveryEntryDrawsInBothLanguagesAndSchemesAndFollowsASwitch
struct LicencesView: View {
    @Environment(LocalizationManager.self) private var loc
    @Bindable var model: LicencesModel

    var body: some View {
        VStack(spacing: 0) {
            Picker(selection: $model.selection) {
                ForEach(LicenceDocument.allCases) { Text(verbatim: model.title($0, loc: loc)).tag($0) }
            } label: {
                EmptyView()
            }
            .pickerStyle(.menu)
            .labelsHidden()
            .id(loc.current)
            .padding(12)
            Divider()
            ScrollView {
                Text(verbatim: model.text)
                    .font(.system(size: 11, design: .monospaced))
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(16)
            }
        }
    }
}

// MARK: - Previews

#if DEBUG
#Preview("Licences — Light") { PreviewCatalog.preview("Licences", .light) }
#Preview("Licences — Dark") { PreviewCatalog.preview("Licences", .dark) }
#Preview("Licences — Turkish") { PreviewCatalog.preview("Licences", .turkish) }
#endif
