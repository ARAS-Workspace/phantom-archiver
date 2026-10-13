import SwiftUI

/// Settings as one two-column form: the defaults Quick Compress and Create Archive start from, what happens after an
/// operation, the language as two radio buttons, the RAR tool's row and the file associations. The radio buttons set
/// the language of the manager the view is drawn with, so a preview in Turkish shows Turkish chosen.
struct SettingsView: View {
    @Environment(LocalizationManager.self) private var loc
    @Bindable var model: SettingsModel

    private static let levels = ["level_store", "level_fastest", "level_fast", "level_normal", "level_good", "level_best"]

    var body: some View {
        Form {
            Section {
                Picker(loc.t("compress_label_format"), selection: $model.defaultFormat) {
                    ForEach(ArchiveFormat.allCases, id: \.self) { Text(model.title(of: $0, loc)).tag($0) }
                }
                .pickerStyle(.menu)
                Picker(loc.t("compress_label_level"), selection: $model.defaultLevel) {
                    ForEach(Self.levels.indices, id: \.self) { Text(loc.t(Self.levels[$0])).tag($0) }
                }
                .pickerStyle(.menu)
                Toggle(loc.t("compress_solid"), isOn: $model.solid)
                Toggle(loc.t("compress_recovery_record"), isOn: $model.recoveryRecord)
            } header: { Text(loc.t("prefs_section_quick_compress")).bold() }
            Section {
                Toggle(loc.t("prefs_reveal_after_extract"), isOn: $model.revealAfterExtract)
                Toggle(loc.t("prefs_reveal_after_compress"), isOn: $model.revealAfterCompress)
                Toggle(loc.t("prefs_check_updates"), isOn: $model.checkUpdates)
            } header: { Text(loc.t("prefs_section_behaviour")).bold().padding(.top, 8) }
            Picker(loc.t("prefs_label_language"), selection: Binding(get: { loc.current }, set: { loc.current = $0 })) {
                ForEach(LocalizationManager.Language.allCases, id: \.self) { Text(verbatim: "\($0.flag) \($0.displayName)").tag($0) }
            }
            .pickerStyle(.radioGroup)
            .horizontalRadioGroupLayout()
            LabeledContent(loc.t("prefs_label_rar_tool")) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(model.toolStatus(loc)).font(.callout).foregroundStyle(.secondary)
                    Button(model.toolButtonTitle(loc), action: model.toolAction)
                }
            }
            LabeledContent(loc.t("prefs_label_files")) {
                Button(loc.t("action_file_associations"), action: model.associations)
            }
        }
        .formStyle(.columns)
        .padding(20)
        .frame(width: 520)
    }
}

// MARK: - Previews

#if DEBUG
#Preview("Settings — Light") { PreviewCatalog.preview("Settings", .light) }
#Preview("Settings — Dark") { PreviewCatalog.preview("Settings", .dark) }
#Preview("Settings — Turkish") { PreviewCatalog.preview("Settings", .turkish) }
#Preview("Settings without the RAR tool — Light") { PreviewCatalog.preview("Settings without the RAR tool", .light) }
#Preview("Settings without the RAR tool — Dark") { PreviewCatalog.preview("Settings without the RAR tool", .dark) }
#Preview("Settings without the RAR tool — Turkish") { PreviewCatalog.preview("Settings without the RAR tool", .turkish) }
#endif
