import AppKit
#if DEBUG
import SwiftUI
#endif

/// @witness SettingsWindowTests
/// @witness PreviewCatalogTests.testEveryEntryDrawsInBothLanguagesAndSchemesAndFollowsASwitch
@MainActor
final class SettingsController: ModelViewController {
    let model: SettingsModel
    private static let levels = CompressionLevel.allCases.map(\.key)
    private static let languages = LocalizationManager.Language.allCases.sorted {
        $0.displayName.localizedStandardCompare($1.displayName) == .orderedAscending
    }
    private let languageName = NSTextField(labelWithString: "")
    private let language = NSPopUpButton(frame: .zero, pullsDown: false)
    private let quickCompress = NSTextField(labelWithString: "")
    private let behaviour = NSTextField(labelWithString: "")
    private let formatName = NSTextField(labelWithString: "")
    private let levelName = NSTextField(labelWithString: "")
    private let toolName = NSTextField(labelWithString: "")
    private let filesName = NSTextField(labelWithString: "")
    private let format = NSPopUpButton(frame: .zero, pullsDown: false)
    private let level = NSPopUpButton(frame: .zero, pullsDown: false)
    private let solid = NSButton(checkboxWithTitle: "", target: nil, action: nil)
    private let recoveryRecord = NSButton(checkboxWithTitle: "", target: nil, action: nil)
    private let revealAfterExtract = NSButton(checkboxWithTitle: "", target: nil, action: nil)
    private let revealAfterCompress = NSButton(checkboxWithTitle: "", target: nil, action: nil)
    private let checkUpdates = NSButton(checkboxWithTitle: "", target: nil, action: nil)
    private let toolStatus = NSTextField(labelWithString: "")
    private let tool = NSButton(title: "", target: nil, action: nil)
    private let associations = NSButton(title: "", target: nil, action: nil)

    init(model: SettingsModel, localization: LocalizationManager) {
        self.model = model
        super.init(localization: localization)
    }

    required init?(coder: NSCoder) { fatalError("SettingsController is made in code") }

    override func build() -> NSView {
        wire()
        for header in [quickCompress, behaviour] { header.font = .boldSystemFont(ofSize: NSFont.systemFontSize) }
        toolStatus.font = .systemFont(ofSize: 12)
        toolStatus.textColor = .secondaryLabelColor
        language.addItems(withTitles: Self.languages.map(\.displayName))
        format.addItems(withTitles: ArchiveFormat.allCases.indices.map { "\($0)" })
        level.addItems(withTitles: Self.levels)
        let toolColumn = NSStackView(views: [toolStatus, tool])
        toolColumn.orientation = .vertical
        toolColumn.alignment = .leading
        toolColumn.spacing = 6
        let grid = NSGridView(views: [
            [languageName, language],
            [NSGridCell.emptyContentView, quickCompress],
            [formatName, format],
            [levelName, level],
            [NSGridCell.emptyContentView, solid],
            [NSGridCell.emptyContentView, recoveryRecord],
            [NSGridCell.emptyContentView, behaviour],
            [NSGridCell.emptyContentView, revealAfterExtract],
            [NSGridCell.emptyContentView, revealAfterCompress],
            [NSGridCell.emptyContentView, checkUpdates],
            [toolName, toolColumn],
            [filesName, associations],
        ])
        grid.column(at: 0).xPlacement = .trailing
        grid.rowAlignment = .firstBaseline
        grid.rowSpacing = 8
        grid.columnSpacing = 8
        for index in [0, 2, 3, 11] { grid.row(at: index).yPlacement = .center }
        for index in [1, 6] { grid.row(at: index).topPadding = 8 }
        let column = NSStackView(views: [grid])
        column.edgeInsets = NSEdgeInsets(top: 20, left: 20, bottom: 20, right: 20)
        column.widthAnchor.constraint(equalToConstant: 520).isActive = true
        return column
    }

    override func render() {
        let loc = localization
        languageName.stringValue = loc.t("prefs_label_language")
        language.selectItem(at: Self.languages.firstIndex(of: loc.current) ?? 0)
        quickCompress.stringValue = loc.t("prefs_section_quick_compress")
        behaviour.stringValue = loc.t("prefs_section_behaviour")
        formatName.stringValue = loc.t("compress_label_format")
        levelName.stringValue = loc.t("compress_label_level")
        toolName.stringValue = loc.t("prefs_label_rar_tool")
        filesName.stringValue = loc.t("prefs_label_files")
        retitle(format, ArchiveFormat.allCases.map { model.title(of: $0, loc) })
        format.selectItem(at: ArchiveFormat.allCases.firstIndex(of: model.defaultFormat) ?? 0)
        retitle(level, Self.levels.map(loc.t))
        level.selectItem(at: model.defaultLevel)
        show(solid, loc.t("compress_solid"), model.solid)
        show(recoveryRecord, loc.t("compress_recovery_record"), model.recoveryRecord)
        show(revealAfterExtract, loc.t("prefs_reveal_after_extract"), model.revealAfterExtract)
        show(revealAfterCompress, loc.t("prefs_reveal_after_compress"), model.revealAfterCompress)
        show(checkUpdates, loc.t("prefs_check_updates"), model.checkUpdates)
        toolStatus.stringValue = model.toolStatus(loc)
        tool.title = model.toolButtonTitle(loc)
        tool.isHidden = !model.showsToolButton
        associations.title = loc.t("action_file_associations")
    }

    private func wire() {
        controls.on(language) { [unowned self] in localization.current = Self.languages[language.indexOfSelectedItem] }
        controls.on(format) { [unowned self] in model.defaultFormat = ArchiveFormat.allCases[format.indexOfSelectedItem] }
        controls.on(level) { [unowned self] in model.defaultLevel = level.indexOfSelectedItem }
        controls.on(solid) { [unowned self] in model.solid = solid.state == .on }
        controls.on(recoveryRecord) { [unowned self] in model.recoveryRecord = recoveryRecord.state == .on }
        controls.on(revealAfterExtract) { [unowned self] in model.revealAfterExtract = revealAfterExtract.state == .on }
        controls.on(revealAfterCompress) { [unowned self] in model.revealAfterCompress = revealAfterCompress.state == .on }
        controls.on(checkUpdates) { [unowned self] in model.checkUpdates = checkUpdates.state == .on }
        controls.on(tool) { [unowned self] in model.toolAction() }
        controls.on(associations) { [unowned self] in model.associations() }
    }

    private func show(_ box: NSButton, _ title: String, _ isOn: Bool) {
        box.title = title
        box.state = isOn ? .on : .off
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
