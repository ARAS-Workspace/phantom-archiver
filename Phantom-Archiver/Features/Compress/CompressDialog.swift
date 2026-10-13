import AppKit

final class CompressDialog: NSWindowController, NSTextFieldDelegate, NSWindowDelegate {
    private let pathField = NSTextField()
    private let formatPopup = NSPopUpButton()
    private let levelPopup = NSPopUpButton()
    private let pwField = NSSecureTextField()
    private let pw2Field = NSSecureTextField()
    private let encryptNamesBox = NSButton(checkboxWithTitle: loc.t("compress_encrypt_names"), target: nil, action: nil)
    private let solidBox = NSButton(checkboxWithTitle: loc.t("compress_solid"), target: nil, action: nil)
    private let rrBox = NSButton(checkboxWithTitle: loc.t("compress_recovery_record"), target: nil, action: nil)
    private let sfxBox = NSButton(checkboxWithTitle: loc.t("compress_sfx"), target: nil, action: nil)
    private let deleteBox = NSButton(checkboxWithTitle: loc.t("compress_delete_sources"), target: nil, action: nil)
    private let volumeField = NSTextField()
    private let hintLabel = NSTextField(labelWithString: "")
    private var result: CompressOptions?
    private let model: CompressFormModel

    init(options: CompressOptions, itemCount: Int) {
        model = CompressFormModel(options: options, itemCount: itemCount)
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 520, height: 470),
                         styleMask: [.titled, .closable], backing: .buffered, defer: false)
        window.title = loc.t("compress_title")
        window.isReleasedWhenClosed = false
        UnseenWindows.apply(to: window)
        super.init(window: window)
        window.delegate = self
        build(itemCount: itemCount)
    }
    required init?(coder: NSCoder) { fatalError() }

    private func build(itemCount: Int) {
        guard let content = window?.contentView else { return }
        let pathRow = makePathRow()
        setUpChoices()
        let header = NSTextField(labelWithString: loc.t("compress_item_count", itemCount))
        header.font = .boldSystemFont(ofSize: 13)

        let grid = makeGrid(pathRow: pathRow)

        let ok = NSButton(title: loc.t("create"), target: self, action: #selector(okPressed))
        ok.keyEquivalent = "\r"
        let cancel = NSButton(title: loc.t("cancel"), target: self, action: #selector(cancelPressed))
        cancel.keyEquivalent = "\u{1b}"
        let buttons = NSStackView(views: [cancel, ok])
        buttons.orientation = .horizontal

        let root = NSStackView(views: [header, grid, buttons])
        root.orientation = .vertical
        root.alignment = .leading
        root.spacing = 16
        root.translatesAutoresizingMaskIntoConstraints = false
        content.addSubview(root)
        NSLayoutConstraint.activate([
            root.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 20),
            root.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -20),
            root.topAnchor.constraint(equalTo: content.topAnchor, constant: 20),
            root.bottomAnchor.constraint(equalTo: content.bottomAnchor, constant: -20),
            buttons.trailingAnchor.constraint(equalTo: root.trailingAnchor),
            pathRow.widthAnchor.constraint(equalToConstant: 360),
        ])
        window?.initialFirstResponder = pathField
        applyFormatRules()
    }

    /// The archive's path, with Browse… beside it.
    private func makePathRow() -> NSStackView {
        pathField.stringValue = model.path
        pathField.placeholderString = loc.t("compress_path_placeholder")
        pathField.usesSingleLineMode = true
        pathField.cell?.wraps = false
        pathField.cell?.isScrollable = true
        pathField.lineBreakMode = .byTruncatingMiddle
        let browse = NSButton(title: loc.t("compress_browse"), target: self, action: #selector(browse))
        let pathRow = NSStackView(views: [pathField, browse])
        pathRow.orientation = .horizontal
        pathField.setContentHuggingPriority(.defaultLow, for: .horizontal)
        return pathRow
    }

    /// The format, level, password, split and option controls, set from the options the dialog opens with.
    private func setUpChoices() {
        formatPopup.addItems(withTitles: ArchiveFormat.allCases.map { $0.title })
        formatPopup.selectItem(at: ArchiveFormat.allCases.firstIndex(of: model.format) ?? 0)
        formatPopup.target = self
        formatPopup.action = #selector(formatChanged)
        levelPopup.addItems(withTitles: [
            loc.t("level_store"), loc.t("level_fastest"), loc.t("level_fast"), loc.t("level_normal"), loc.t("level_good"),
            loc.t("level_best"),
        ])
        levelPopup.selectItem(at: model.level)
        pwField.placeholderString = loc.t("compress_password_placeholder")
        pw2Field.placeholderString = loc.t("compress_password_repeat_placeholder")
        pwField.delegate = self
        volumeField.placeholderString = loc.t("compress_volume_placeholder")
        for f in [volumeField, pwField, pw2Field] as [NSTextField] {
            f.usesSingleLineMode = true
            f.cell?.wraps = false
            f.cell?.isScrollable = true
        }
        encryptNamesBox.state = model.encryptNames ? .on : .off
        solidBox.state = model.solid ? .on : .off
        rrBox.state = model.recoveryRecord ? .on : .off
        sfxBox.state = model.sfx ? .on : .off
        sfxBox.target = self
        sfxBox.action = #selector(sfxChanged)
        deleteBox.state = model.deleteAfter ? .on : .off
        hintLabel.font = .systemFont(ofSize: 10)
        hintLabel.textColor = .secondaryLabelColor
        hintLabel.lineBreakMode = .byTruncatingTail
        hintLabel.maximumNumberOfLines = 1
        hintLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        hintLabel.widthAnchor.constraint(equalToConstant: 350).isActive = true
    }

    /// The labels on the left and the controls on the right, one row each.
    private func makeGrid(pathRow: NSStackView) -> NSGridView {
        func label(_ s: String) -> NSTextField {
            let field = NSTextField(labelWithString: s)
            field.alignment = .right
            return field
        }
        let formatCell = NSStackView(views: [formatPopup, hintLabel])
        formatCell.orientation = .vertical
        formatCell.alignment = .leading
        formatCell.spacing = 4

        let grid = NSGridView(views: [
            [label(loc.t("compress_label_archive")), pathRow],
            [label(loc.t("compress_label_format")), formatCell],
            [label(loc.t("compress_label_level")), levelPopup],
            [label(loc.t("compress_label_password")), pwField],
            [label(loc.t("compress_label_password_repeat")), pw2Field],
            [NSGridCell.emptyContentView, encryptNamesBox],
            [label(loc.t("compress_label_volumes")), volumeField],
            [label(loc.t("compress_label_options")), solidBox],
            [NSGridCell.emptyContentView, rrBox],
            [NSGridCell.emptyContentView, sfxBox],
            [NSGridCell.emptyContentView, deleteBox],
        ])
        grid.rowSpacing = 8
        grid.columnSpacing = 10
        grid.column(at: 0).xPlacement = .trailing
        grid.column(at: 1).width = 360
        return grid
    }

    private var selectedFormat: ArchiveFormat {
        let list = ArchiveFormat.allCases
        let i = formatPopup.indexOfSelectedItem
        return i >= 0 && i < list.count ? list[i] : (list.first ?? .zip)
    }

    @objc private func formatChanged() {
        model.path = pathField.stringValue
        model.format = selectedFormat
        pathField.stringValue = model.path
        applyFormatRules()
    }

    @objc private func sfxChanged() {
        model.path = pathField.stringValue
        model.sfx = sfxBox.state == .on
        pathField.stringValue = model.path
    }

    func controlTextDidChange(_ obj: Notification) {
        model.password = pwField.stringValue
        applyFormatRules()
    }

    private func applyFormatRules() {
        levelPopup.isEnabled = model.takesLevel
        pwField.isEnabled = model.takesPassword
        pw2Field.isEnabled = model.takesPassword
        encryptNamesBox.isEnabled = model.takesEncryptNames
        solidBox.isEnabled = model.takesSolid
        rrBox.isEnabled = model.takesRecoveryRecord
        sfxBox.isEnabled = model.takesSfx
        volumeField.isEnabled = model.takesVolumes
        hintLabel.stringValue = model.hint(loc)
    }

    @objc private func browse() {
        var panel = Panel(kind: .save)
        panel.title = loc.t("compress_save_panel_title")
        panel.name = (pathField.stringValue as NSString).lastPathComponent
        panel.directory = URL(fileURLWithPath: (pathField.stringValue as NSString).deletingLastPathComponent)
        if let url = Dialogs.choose(panel).first { pathField.stringValue = url.path }
    }

    @objc private func okPressed() {
        model.path = pathField.stringValue
        model.level = levelPopup.indexOfSelectedItem
        model.password = pwField.stringValue
        model.passwordRepeat = pw2Field.stringValue
        model.encryptNames = encryptNamesBox.state == .on
        model.solid = solidBox.state == .on
        model.recoveryRecord = rrBox.state == .on
        model.sfx = sfxBox.state == .on
        model.deleteAfter = deleteBox.state == .on
        model.volumeSize = volumeField.stringValue
        switch model.create() {
        case .noPath: NSSound.beep()
        case .noRarTool: break
        case .passwordsDiffer:
            Dialogs.error(loc.t("compress_password_mismatch_title"), loc.t("compress_password_mismatch_message"))
        case .create(let chosen):
            result = chosen
            NSApp.stopModal(withCode: .OK)
        }
    }

    @objc private func cancelPressed() { NSApp.stopModal(withCode: .cancel) }

    /// The close button cancels, as Cancel and Esc do, and leaves the window to run(), which takes it away once the
    /// modal run has ended. Closed, the window went and left the app in its modal run, with no window to answer.
    func windowShouldClose(_ sender: NSWindow) -> Bool {
        cancelPressed()
        return false
    }

    /// Shows modally; returns nil on cancel.
    func run() -> CompressOptions? {
        guard let window else { return nil }
        Dialogs.activate()
        // Size the window to the height its content needs (so extra space is not spread between the rows)
        if let content = window.contentView {
            content.layoutSubtreeIfNeeded()
            let fit = content.fittingSize
            window.setContentSize(NSSize(width: max(fit.width, 520), height: fit.height))
        }
        window.center()
        let code = NSApp.runModal(for: window)
        window.orderOut(nil)
        return code == .OK ? result : nil
    }
}
