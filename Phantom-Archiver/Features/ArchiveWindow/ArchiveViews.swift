import AppKit

final class ArchiveOutlineView: NSOutlineView {
    var onReturn: (() -> Void)?
    var onSpace: (() -> Void)?
    override func keyDown(with event: NSEvent) {
        let mods = event.modifierFlags.intersection(.deviceIndependentFlagsMask).subtracting(.numericPad)
        if mods.isEmpty, let ch = event.charactersIgnoringModifiers?.unicodeScalars.first {
            if ch == "\r" || ch == "\u{3}" { onReturn?(); return }
            if ch == " " { onSpace?(); return }
        }
        super.keyDown(with: event)
    }
}
