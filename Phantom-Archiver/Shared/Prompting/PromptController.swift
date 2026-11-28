import AppKit
#if DEBUG
import SwiftUI
#endif

/// @witness PromptWindowTests
/// @witness AppKitPrompterTests
@MainActor
final class PromptController: ModelViewController {
    let model: PromptModel
    private let heading = NSTextField(wrappingLabelWithString: "")
    private let message = NSTextField(wrappingLabelWithString: "")
    private var boxes: [NSButton] = []
    private var notes: [NSTextField] = []
    private let secure = NSSecureTextField()
    private let plain = NSTextField()
    private let showPassword = NSButton(checkboxWithTitle: "", target: nil, action: nil)
    private let suppression = NSButton(checkboxWithTitle: "", target: nil, action: nil)
    private var buttons: [NSButton] = []

    init(model: PromptModel, localization: LocalizationManager) {
        self.model = model
        super.init(localization: localization)
    }

    required init?(coder: NSCoder) { fatalError("PromptController is made in code") }

    private var width: CGFloat { model.details == nil ? 340 : 420 }

    override func build() -> NSView {
        let inner = width - 40
        heading.font = .boldSystemFont(ofSize: NSFont.systemFontSize)
        message.font = .systemFont(ofSize: 12)
        for label in [heading, message] {
            label.alignment = .center
            label.preferredMaxLayoutWidth = inner
        }
        var rows: [NSView] = [icon(), heading, message]
        if !model.choices.isEmpty { rows.append(choices(inner)) }
        if model.asksPassword { rows.append(password(inner)) }
        if let details = model.details { rows.append(detailsView(details, inner)) }
        if model.suppression != nil {
            controls.on(suppression) { [unowned self] in model.suppressed = suppression.state == .on }
            rows.append(leading(suppression, inner))
        }
        rows.append(buttonRow(inner))
        let column = NSStackView(views: rows)
        column.orientation = .vertical
        column.alignment = .centerX
        column.spacing = 10
        column.setCustomSpacing(16, after: rows[rows.count - 2])
        column.edgeInsets = NSEdgeInsets(top: 20, left: 20, bottom: 20, right: 20)
        column.widthAnchor.constraint(equalToConstant: width).isActive = true
        return column
    }

    override func render() {
        heading.stringValue = model.title.read(localization)
        let text = model.message.read(localization)
        message.stringValue = text
        message.isHidden = text.isEmpty
        for (index, choice) in model.choices.enumerated() {
            boxes[index].title = choice.title.read(localization)
            boxes[index].state = model.chosen[index] ? .on : .off
            notes[index].stringValue = choice.detail.read(localization)
        }
        for field in [secure, plain] {
            field.placeholderString = localization.t("password_field")
            if field.stringValue != model.password { field.stringValue = model.password }
        }
        secure.isHidden = model.showsPassword
        plain.isHidden = !model.showsPassword
        showPassword.title = localization.t("password_show")
        showPassword.state = model.showsPassword ? .on : .off
        suppression.title = model.suppression?.read(localization) ?? ""
        suppression.state = model.suppressed ? .on : .off
        for (index, button) in buttons.enumerated() { button.title = model.buttons[index].read(localization) }
    }

    // MARK: Parts

    private func icon() -> NSImageView {
        let image = NSImageView()
        image.imageScaling = .scaleProportionallyUpOrDown
        switch model.icon {
        case .app: image.image = NSApp.applicationIconImage
        case .caution: image.image = NSImage(named: NSImage.cautionName)
        case .lock:
            image.image = NSImage(systemSymbolName: "lock.fill", accessibilityDescription: nil)?
                .withSymbolConfiguration(.init(pointSize: 44, weight: .regular))
            image.contentTintColor = .secondaryLabelColor
            image.imageScaling = .scaleNone
        }
        image.widthAnchor.constraint(equalToConstant: 64).isActive = true
        image.heightAnchor.constraint(equalToConstant: 64).isActive = true
        return image
    }

    private func choices(_ inner: CGFloat) -> NSView {
        let rows = model.choices.indices.map { index -> NSView in
            let box = NSButton(checkboxWithTitle: "", target: nil, action: nil)
            controls.on(box) { [unowned self] in model.chosen[index] = box.state == .on }
            let note = NSTextField(wrappingLabelWithString: "")
            note.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
            note.textColor = model.choices[index].warns ? .systemOrange : .secondaryLabelColor
            note.preferredMaxLayoutWidth = inner - 20
            boxes.append(box)
            notes.append(note)
            let row = NSStackView(views: [box, note])
            row.orientation = .vertical
            row.alignment = .leading
            row.spacing = 1
            note.leadingAnchor.constraint(equalTo: row.leadingAnchor, constant: 20).isActive = true
            return row
        }
        let stack = NSStackView(views: rows)
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 8
        stack.widthAnchor.constraint(equalToConstant: inner).isActive = true
        return stack
    }

    /// @witness PromptWindowTests.testThePasswordReachesTheReplyShownOrHidden
    private func password(_ inner: CGFloat) -> NSView {
        for field in [secure, plain] {
            controls.edits(field) { [unowned self] in model.password = $0 }
            field.widthAnchor.constraint(equalToConstant: inner).isActive = true
        }
        controls.on(showPassword) { [unowned self] in
            model.showsPassword = showPassword.state == .on
            render()
            view.window?.makeFirstResponder(model.showsPassword ? plain : secure)
        }
        let stack = NSStackView(views: [secure, plain, showPassword])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 6
        return stack
    }

    private func detailsView(_ details: String, _ inner: CGFloat) -> NSView {
        let text = NSTextView()
        text.string = details
        text.font = .monospacedSystemFont(ofSize: 10, weight: .regular)
        text.isEditable = false
        text.textContainerInset = NSSize(width: 4, height: 4)
        text.autoresizingMask = [.width]
        let scroll = NSScrollView()
        scroll.documentView = text
        scroll.hasVerticalScroller = true
        scroll.borderType = .bezelBorder
        scroll.widthAnchor.constraint(equalToConstant: inner).isActive = true
        scroll.heightAnchor.constraint(equalToConstant: 140).isActive = true
        text.frame = CGRect(x: 0, y: 0, width: inner, height: 140)
        return scroll
    }

    private func leading(_ control: NSView, _ inner: CGFloat) -> NSView {
        let row = NSStackView()
        row.setViews([control], in: .leading)
        row.widthAnchor.constraint(equalToConstant: inner).isActive = true
        return row
    }

    private func buttonRow(_ inner: CGFloat) -> NSView {
        buttons = model.buttons.indices.map { index in
            let button = NSButton(title: "", target: nil, action: nil)
            button.controlSize = .large
            controls.on(button) { [unowned self] in model.press(index) }
            if index == 0 { button.keyEquivalent = "\r" } else if index == model.cancelButton { button.keyEquivalent = "\u{1b}" }
            return button
        }
        let sideBySide = buttons.count <= 2
        let row = NSStackView(views: sideBySide ? buttons.reversed() : buttons)
        row.orientation = sideBySide ? .horizontal : .vertical
        row.distribution = .fillEqually
        row.widthAnchor.constraint(equalToConstant: inner).isActive = true
        if !sideBySide { for button in buttons { button.widthAnchor.constraint(equalToConstant: inner).isActive = true } }
        return row
    }
}

// MARK: - Previews

#if DEBUG
#Preview("Question associations — Light") { PreviewCatalog.preview("Question associations", .light) }
#Preview("Question associations — Dark") { PreviewCatalog.preview("Question associations", .dark) }
#Preview("Question associations — Turkish") { PreviewCatalog.preview("Question associations", .turkish) }
#Preview("Question not again — Light") { PreviewCatalog.preview("Question not again", .light) }
#Preview("Question not again — Dark") { PreviewCatalog.preview("Question not again", .dark) }
#Preview("Question not again — Turkish") { PreviewCatalog.preview("Question not again", .turkish) }
#Preview("Question update — Light") { PreviewCatalog.preview("Question update", .light) }
#Preview("Question update — Dark") { PreviewCatalog.preview("Question update", .dark) }
#Preview("Question update — Turkish") { PreviewCatalog.preview("Question update", .turkish) }
#Preview("Error with details — Light") { PreviewCatalog.preview("Error with details", .light) }
#Preview("Error with details — Dark") { PreviewCatalog.preview("Error with details", .dark) }
#Preview("Error with details — Turkish") { PreviewCatalog.preview("Error with details", .turkish) }
#Preview("Information — Light") { PreviewCatalog.preview("Information", .light) }
#Preview("Information — Dark") { PreviewCatalog.preview("Information", .dark) }
#Preview("Information — Turkish") { PreviewCatalog.preview("Information", .turkish) }
#Preview("Password — Light") { PreviewCatalog.preview("Password", .light) }
#Preview("Password — Dark") { PreviewCatalog.preview("Password", .dark) }
#Preview("Password — Turkish") { PreviewCatalog.preview("Password", .turkish) }
#Preview("Overwrite — Light") { PreviewCatalog.preview("Overwrite", .light) }
#Preview("Overwrite — Dark") { PreviewCatalog.preview("Overwrite", .dark) }
#Preview("Overwrite — Turkish") { PreviewCatalog.preview("Overwrite", .turkish) }
#endif
