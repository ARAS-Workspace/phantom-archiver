import AppKit
#if DEBUG
import SwiftUI
#endif

/// @witness ProgressWindowTests
/// @witness PreviewCatalogTests.testEveryEntryDrawsInBothLanguagesAndSchemesAndFollowsASwitch
@MainActor
final class OperationProgressController: ModelViewController {
    let model: OperationProgress
    private let icon: NSImage
    private var showsDetails: Bool
    private let heading = NSTextField(labelWithString: "")
    private let status = NSTextField(labelWithString: "")
    private let bar = NSProgressIndicator()
    private let stop = NSButton(image: NSImage(), target: nil, action: nil)
    private let detail = NSTextField(labelWithString: "")
    private let disclosure = NSButton(title: "", target: nil, action: nil)
    private let log = ItemLogView()

    init(model: OperationProgress, icon: NSImage, showsDetails: Bool = false, localization: LocalizationManager) {
        self.model = model
        self.icon = icon
        self.showsDetails = showsDetails
        super.init(localization: localization)
    }

    required init?(coder: NSCoder) { fatalError("OperationProgressController is made in code") }

    override func build() -> NSView {
        heading.font = .boldSystemFont(ofSize: NSFont.systemFontSize)
        heading.lineBreakMode = .byTruncatingMiddle
        status.font = .systemFont(ofSize: 12)
        status.textColor = .secondaryLabelColor
        status.lineBreakMode = .byTruncatingHead
        detail.font = .monospacedDigitSystemFont(ofSize: 12, weight: .regular)
        detail.textColor = .secondaryLabelColor
        for label in [heading, status, detail] { label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal) }
        bar.style = .bar
        bar.isIndeterminate = false
        bar.minValue = 0
        bar.maxValue = 1
        stop.image = NSImage(systemSymbolName: "xmark.circle.fill", accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: 15, weight: .regular))
        stop.contentTintColor = .secondaryLabelColor
        stop.isBordered = false
        stop.keyEquivalent = "\u{1b}"
        controls.on(stop) { [unowned self] in model.cancel() }
        disclosure.isBordered = false
        disclosure.imagePosition = .imageLeading
        disclosure.font = .systemFont(ofSize: 12)
        disclosure.contentTintColor = .secondaryLabelColor
        controls.on(disclosure) { [unowned self] in
            showsDetails.toggle()
            showDetails()
            fit()
        }
        showDetails()
        let barRow = NSStackView(views: [bar, stop])
        barRow.spacing = 8
        let column = NSStackView(views: [heading, status, barRow, detail, disclosure, log])
        column.orientation = .vertical
        column.alignment = .leading
        column.spacing = 6
        column.setCustomSpacing(8, after: detail)
        for view in [heading, status, barRow, detail, log] {
            view.widthAnchor.constraint(equalTo: column.widthAnchor).isActive = true
        }
        return layout(NSImageView(image: icon), beside: column)
    }

    private func layout(_ image: NSImageView, beside column: NSView) -> NSView {
        let content = NSView()
        for view in [image, column] {
            view.translatesAutoresizingMaskIntoConstraints = false
            content.addSubview(view)
        }
        NSLayoutConstraint.activate([
            content.widthAnchor.constraint(equalToConstant: 460),
            image.widthAnchor.constraint(equalToConstant: 48),
            image.heightAnchor.constraint(equalToConstant: 48),
            image.topAnchor.constraint(equalTo: content.topAnchor, constant: 20),
            image.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 20),
            column.topAnchor.constraint(equalTo: content.topAnchor, constant: 20),
            column.leadingAnchor.constraint(equalTo: image.trailingAnchor, constant: 14),
            column.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -20),
            column.bottomAnchor.constraint(equalTo: content.bottomAnchor, constant: -20),
        ])
        return content
    }

    override func render() {
        let loc = localization
        heading.stringValue = model.title(loc)
        status.stringValue = model.status(loc)
        bar.doubleValue = model.fraction ?? 0
        stop.isEnabled = !model.isCancelling
        stop.cell?.setAccessibilityLabel(loc.t("progress_stop"))
        stop.toolTip = loc.t("progress_stop")
        detail.stringValue = model.detail(loc)
        disclosure.title = loc.t("progress_details")
        log.show(model.log)
    }

    private func showDetails() {
        disclosure.image = NSImage(systemSymbolName: showsDetails ? "chevron.down" : "chevron.right", accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: 9, weight: .semibold))
        log.isHidden = !showsDetails
    }
}

/// @witness ProgressWindowTests.testTheLogStartsAtTheTopAndKeepsTheLastInSight
@MainActor
final class ItemLogView: NSScrollView {
    private let text = NSTextView()
    private var shown = 0

    init() {
        super.init(frame: CGRect(x: 0, y: 0, width: 400, height: 110))
        text.font = .monospacedSystemFont(ofSize: 11, weight: .regular)
        text.textColor = .secondaryLabelColor
        text.isEditable = false
        text.textContainerInset = NSSize(width: 4, height: 6)
        text.autoresizingMask = [.width]
        text.frame = bounds
        documentView = text
        hasVerticalScroller = true
        borderType = .bezelBorder
        heightAnchor.constraint(equalToConstant: 110).isActive = true
    }

    required init?(coder: NSCoder) { fatalError("ItemLogView is made in code") }

    func show(_ items: [String]) {
        guard items.count > shown else { return }
        let line = NSMutableParagraphStyle()
        line.lineBreakMode = .byTruncatingMiddle
        let attributes: [NSAttributedString.Key: Any] = [.font: text.font as Any, .foregroundColor: NSColor.secondaryLabelColor,
                                                         .paragraphStyle: line]
        let added = items[shown...].joined(separator: "\n")
        text.textStorage?.append(NSAttributedString(string: (shown == 0 ? "" : "\n") + added, attributes: attributes))
        shown = items.count
        text.scrollToEndOfDocument(nil)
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
