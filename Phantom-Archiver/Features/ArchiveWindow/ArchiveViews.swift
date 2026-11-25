import AppKit

/// @witness ArchiveWindowBrowsingTests.testCommandArrowsOpenAndCloseTheFoldersSelected
/// @witness ArchiveWindowBrowsingTests.testReturnAndEnterOpenTheSelectionAndSpaceLooksAtIt
final class ArchiveOutlineView: NSOutlineView {
    var onReturn: (() -> Void)?
    var onSpace: (() -> Void)?
    override func keyDown(with event: NSEvent) {
        let mods = event.modifierFlags.intersection(.deviceIndependentFlagsMask).subtracting([.numericPad, .function])
        if let ch = event.charactersIgnoringModifiers?.unicodeScalars.first {
            if mods.isEmpty, ch == "\r" || ch == "\u{3}" { onReturn?(); return }
            if mods.isEmpty, ch == " " { onSpace?(); return }
            if mods == .command, let open = [NSRightArrowFunctionKey: true, NSLeftArrowFunctionKey: false][Int(ch.value)] {
                let items = selectedRowIndexes.compactMap { item(atRow: $0) }
                for item in items {
                    if open { expandItem(item) } else { collapseItem(item) }
                }
                return
            }
        }
        super.keyDown(with: event)
    }
}
