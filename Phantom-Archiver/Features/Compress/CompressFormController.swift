import AppKit
#if DEBUG
import SwiftUI
#endif

/// @witness CompressWindowTests
/// @witness PreviewCatalogTests.testEveryEntryDrawsInBothLanguagesAndSchemesAndFollowsASwitch
@MainActor
final class CompressFormController: ModelViewController {
    let model: CompressFormModel
    private static let levels = ["level_store", "level_fastest", "level_fast", "level_normal", "level_good", "level_best"]
    private static let names = ["compress_label_archive", "compress_label_format", "compress_label_level", "compress_label_password",
                                "compress_label_password_repeat", "compress_label_volumes", "compress_label_options"]
    private let header = NSTextField(labelWithString: "")
    private let labels = names.map { _ in NSTextField(labelWithString: "") }
    private let path = NSTextField()
    private let browse = NSButton(title: "", target: nil, action: nil)
    private let format = NSPopUpButton(frame: .zero, pullsDown: false)
    private let hint = NSTextField(wrappingLabelWithString: "")
    private let level = NSPopUpButton(frame: .zero, pullsDown: false)
    private let password = NSSecureTextField()
    private let passwordRepeat = NSSecureTextField()
    private let encryptNames = NSButton(checkboxWithTitle: "", target: nil, action: nil)
    private let volumes = NSTextField()
    private let solid = NSButton(checkboxWithTitle: "", target: nil, action: nil)
    private let recoveryRecord = NSButton(checkboxWithTitle: "", target: nil, action: nil)
    private let sfx = NSButton(checkboxWithTitle: "", target: nil, action: nil)
    private let deleteAfter = NSButton(checkboxWithTitle: "", target: nil, action: nil)
    private let cancel = NSButton(title: "", target: nil, action: nil)
    private let create = NSButton(title: "", target: nil, action: nil)

    init(model: CompressFormModel, localization: LocalizationManager) {
        self.model = model
        super.init(localization: localization)
    }

    required init?(coder: NSCoder) { fatalError("CompressFormController is made in code") }

    override func build() -> NSView {
        wire()
        header.font = .boldSystemFont(ofSize: NSFont.systemFontSize)
        hint.font = .systemFont(ofSize: 10)
        hint.textColor = .secondaryLabelColor
        hint.preferredMaxLayoutWidth = 360
        hint.maximumNumberOfLines = 2
        path.lineBreakMode = .byTruncatingMiddle
        path.usesSingleLineMode = true
        path.widthAnchor.constraint(equalToConstant: 300).isActive = true
        format.addItems(withTitles: ArchiveFormat.allCases.indices.map { "\($0)" })
        level.addItems(withTitles: Self.levels)
        cancel.keyEquivalent = "\u{1b}"
        create.keyEquivalent = "\r"
        let buttons = NSStackView()
        buttons.setViews([cancel, create], in: .trailing)
        buttons.widthAnchor.constraint(equalToConstant: 500).isActive = true
        let column = NSStackView(views: [header, grid(), buttons])
        column.orientation = .vertical
        column.alignment = .leading
        column.spacing = 16
        column.edgeInsets = NSEdgeInsets(top: 20, left: 20, bottom: 20, right: 20)
        column.widthAnchor.constraint(equalToConstant: 540).isActive = true
        return column
    }

    override func render() {
        let loc = localization
        header.stringValue = loc.t("compress_item_count", model.itemCount)
        for (label, key) in zip(labels, Self.names) { label.stringValue = loc.t(key) }
        if path.stringValue != model.path { path.stringValue = model.path }
        path.placeholderString = loc.t("compress_path_placeholder")
        browse.title = loc.t("compress_browse")
        retitle(format, ArchiveFormat.allCases.map { model.title(of: $0, loc) })
        format.selectItem(at: ArchiveFormat.allCases.firstIndex(of: model.format) ?? 0)
        hint.stringValue = model.hint(loc)
        retitle(level, Self.levels.map(loc.t))
        level.selectItem(at: model.level)
        level.isEnabled = model.takesLevel
        show(password, model.password, placeholder: loc.t("compress_password_placeholder"), open: model.takesPassword)
        show(passwordRepeat, model.passwordRepeat, placeholder: loc.t("compress_password_repeat_placeholder"), open: model.takesPassword)
        show(volumes, model.volumeSize, placeholder: loc.t("compress_volume_placeholder"), open: model.takesVolumes)
        show(encryptNames, loc.t("compress_encrypt_names"), model.encryptNames, open: model.takesEncryptNames)
        show(solid, loc.t("compress_solid"), model.solid, open: model.takesSolid)
        show(recoveryRecord, loc.t("compress_recovery_record"), model.recoveryRecord, open: model.takesRecoveryRecord)
        show(sfx, loc.t("compress_sfx"), model.sfx, open: model.takesSfx)
        show(deleteAfter, loc.t("compress_delete_sources"), model.deleteAfter, open: true)
        cancel.title = loc.t("cancel")
        create.title = loc.t("create")
    }

    // MARK: Parts

    private func wire() {
        controls.edits(path) { [unowned self] in model.path = $0 }
        controls.edits(password) { [unowned self] in model.password = $0 }
        controls.edits(passwordRepeat) { [unowned self] in model.passwordRepeat = $0 }
        controls.edits(volumes) { [unowned self] in model.volumeSize = $0 }
        controls.on(browse) { [unowned self] in model.browse() }
        controls.on(format) { [unowned self] in model.format = ArchiveFormat.allCases[format.indexOfSelectedItem] }
        controls.on(level) { [unowned self] in model.level = level.indexOfSelectedItem }
        controls.on(encryptNames) { [unowned self] in model.encryptNames = encryptNames.state == .on }
        controls.on(solid) { [unowned self] in model.solid = solid.state == .on }
        controls.on(recoveryRecord) { [unowned self] in model.recoveryRecord = recoveryRecord.state == .on }
        controls.on(sfx) { [unowned self] in model.sfx = sfx.state == .on }
        controls.on(deleteAfter) { [unowned self] in model.deleteAfter = deleteAfter.state == .on }
        controls.on(cancel) { [unowned self] in model.cancel() }
        controls.on(create) { [unowned self] in model.submit() }
    }

    private func grid() -> NSGridView {
        let archive = NSStackView(views: [path, browse])
        let options = NSStackView(views: [solid, recoveryRecord, sfx, deleteAfter])
        options.orientation = .vertical
        options.alignment = .leading
        options.spacing = 6
        let grid = NSGridView(views: [
            [labels[0], archive],
            [labels[1], format],
            [NSGridCell.emptyContentView, hint],
            [labels[2], level],
            [labels[3], password],
            [labels[4], passwordRepeat],
            [NSGridCell.emptyContentView, encryptNames],
            [labels[5], volumes],
            [labels[6], options],
        ])
        grid.column(at: 0).xPlacement = .trailing
        grid.rowAlignment = .firstBaseline
        grid.rowSpacing = 8
        grid.columnSpacing = 8
        for index in [0, 1, 3, 4, 5, 7] { grid.row(at: index).yPlacement = .center }
        grid.row(at: 8).rowAlignment = .none
        grid.row(at: 8).yPlacement = .top
        return grid
    }

    private func show(_ field: NSTextField, _ text: String, placeholder: String, open: Bool) {
        if field.stringValue != text { field.stringValue = text }
        field.placeholderString = placeholder
        field.isEnabled = open
    }

    private func show(_ box: NSButton, _ title: String, _ isOn: Bool, open: Bool) {
        box.title = title
        box.state = isOn ? .on : .off
        box.isEnabled = open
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
