import SwiftUI

/// Create Archive's form, two columns as macOS lays one out: the archive and Browse…, the format with its hint, the
/// level, the password twice and encrypting names, the split size and the options, the choices the format does not
/// take dimmed; Cancel answers Esc and Create Return.
struct CompressFormView: View {
    @Environment(LocalizationManager.self) private var loc
    @Bindable var model: CompressFormModel

    private static let levels = ["level_store", "level_fastest", "level_fast", "level_normal", "level_good", "level_best"]

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(loc.t("compress_item_count", model.itemCount)).font(.headline)
            Form {
                archiveRows
                passwordRows
                TextField(loc.t("compress_label_volumes"), text: $model.volumeSize, prompt: Text(loc.t("compress_volume_placeholder")))
                    .disabled(!model.takesVolumes)
                LabeledContent(loc.t("compress_label_options")) { options }
            }
            .formStyle(.columns)
            HStack {
                Spacer()
                Button(loc.t("cancel"), action: model.cancel).keyboardShortcut(.cancelAction)
                Button(loc.t("create"), action: model.submit).keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 540)
    }

    @ViewBuilder
    private var archiveRows: some View {
        LabeledContent(loc.t("compress_label_archive")) {
            HStack {
                TextField("", text: $model.path, prompt: Text(loc.t("compress_path_placeholder"))).truncationMode(.middle)
                Button(loc.t("compress_browse"), action: model.browse)
            }
        }
        Picker(loc.t("compress_label_format"), selection: $model.format) {
            ForEach(ArchiveFormat.allCases, id: \.self) { Text(model.title(of: $0, loc)).tag($0) }
        }
        .pickerStyle(.menu)
        LabeledContent("") {
            Text(model.hint(loc)).font(.caption).foregroundStyle(.secondary).lineLimit(2).frame(width: 360, alignment: .leading)
        }
        Picker(loc.t("compress_label_level"), selection: $model.level) {
            ForEach(Self.levels.indices, id: \.self) { Text(loc.t(Self.levels[$0])).tag($0) }
        }
        .pickerStyle(.menu)
        .disabled(!model.takesLevel)
    }

    @ViewBuilder
    private var passwordRows: some View {
        SecureField(loc.t("compress_label_password"), text: $model.password, prompt: Text(loc.t("compress_password_placeholder")))
            .disabled(!model.takesPassword)
        SecureField(loc.t("compress_label_password_repeat"), text: $model.passwordRepeat,
                    prompt: Text(loc.t("compress_password_repeat_placeholder")))
            .disabled(!model.takesPassword)
        Toggle(loc.t("compress_encrypt_names"), isOn: $model.encryptNames).disabled(!model.takesEncryptNames)
    }

    private var options: some View {
        VStack(alignment: .leading, spacing: 6) {
            Toggle(loc.t("compress_solid"), isOn: $model.solid).disabled(!model.takesSolid)
            Toggle(loc.t("compress_recovery_record"), isOn: $model.recoveryRecord).disabled(!model.takesRecoveryRecord)
            Toggle(loc.t("compress_sfx"), isOn: $model.sfx).disabled(!model.takesSfx)
            Toggle(loc.t("compress_delete_sources"), isOn: $model.deleteAfter)
        }
    }
}

// MARK: - Previews

#if DEBUG
#Preview("Create Archive ZIP — Light") { PreviewCatalog.preview("Create Archive ZIP", .light) }
#Preview("Create Archive ZIP — Dark") { PreviewCatalog.preview("Create Archive ZIP", .dark) }
#Preview("Create Archive ZIP — Turkish") { PreviewCatalog.preview("Create Archive ZIP", .turkish) }
#Preview("Create Archive RAR — Light") { PreviewCatalog.preview("Create Archive RAR", .light) }
#Preview("Create Archive RAR — Dark") { PreviewCatalog.preview("Create Archive RAR", .dark) }
#Preview("Create Archive RAR — Turkish") { PreviewCatalog.preview("Create Archive RAR", .turkish) }
#Preview("Create Archive RAR without the tool — Light") { PreviewCatalog.preview("Create Archive RAR without the tool", .light) }
#Preview("Create Archive RAR without the tool — Dark") { PreviewCatalog.preview("Create Archive RAR without the tool", .dark) }
#Preview("Create Archive RAR without the tool — Turkish") { PreviewCatalog.preview("Create Archive RAR without the tool", .turkish) }
#Preview("Create Archive 7z with a password — Light") { PreviewCatalog.preview("Create Archive 7z with a password", .light) }
#Preview("Create Archive 7z with a password — Dark") { PreviewCatalog.preview("Create Archive 7z with a password", .dark) }
#Preview("Create Archive 7z with a password — Turkish") { PreviewCatalog.preview("Create Archive 7z with a password", .turkish) }
#Preview("Create Archive TAR.GZ — Light") { PreviewCatalog.preview("Create Archive TAR.GZ", .light) }
#Preview("Create Archive TAR.GZ — Dark") { PreviewCatalog.preview("Create Archive TAR.GZ", .dark) }
#Preview("Create Archive TAR.GZ — Turkish") { PreviewCatalog.preview("Create Archive TAR.GZ", .turkish) }
#Preview("Create Archive long path — Light") { PreviewCatalog.preview("Create Archive long path", .light) }
#Preview("Create Archive long path — Dark") { PreviewCatalog.preview("Create Archive long path", .dark) }
#Preview("Create Archive long path — Turkish") { PreviewCatalog.preview("Create Archive long path", .turkish) }
#Preview("Create Archive many items — Light") { PreviewCatalog.preview("Create Archive many items", .light) }
#Preview("Create Archive many items — Dark") { PreviewCatalog.preview("Create Archive many items", .dark) }
#Preview("Create Archive many items — Turkish") { PreviewCatalog.preview("Create Archive many items", .turkish) }
#endif
