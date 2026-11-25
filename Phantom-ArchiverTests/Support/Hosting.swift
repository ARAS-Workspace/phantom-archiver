import ApplicationServices
import SwiftUI
import XCTest
@testable import PhantomArchiver

/// SwiftUI drawn and driven the way the tests may: without a window where that is enough, otherwise in a window no one
/// sees. A hosting view with no window draws text, controls and representables, the same state into the same bytes;
/// the first pass after a change can still show the state before it, so an image is taken once two passes agree.
@MainActor
enum Hosting {
    enum Key {
        case `return`, escape
    }

    /// A view that asks for no room draws nothing to compare.
    struct NothingDrawn: Error {}

    /// A view whose passes never agreed was still changing what it draws.
    struct Unsettled: Error {}

    /// A hosting view for `content` in `scheme`, given as the view's appearance: SwiftUI's color scheme and the AppKit
    /// views inside follow it, whatever appearance the Mac is in. A test keeps it to change the model or the language
    /// between images.
    static func view<Content: View>(_ content: Content, scheme: ColorScheme = .light) -> NSView {
        let host = NSHostingView(rootView: content)
        host.appearance = NSAppearance(named: scheme == .dark ? .darkAqua : .aqua)
        host.frame = CGRect(origin: .zero, size: host.fittingSize)
        return host
    }

    /// What `host` draws now, at `size` or the size it asks for, once two passes agree; Unsettled when none of
    /// `passes` do.
    static func image(of host: NSView, size: CGSize? = nil, passes: Int = 5) throws -> NSBitmapImageRep {
        var last = try draw(host, size: size)
        for _ in 1..<passes {
            let next = try draw(host, size: size)
            if same(next, last) { return next }
            last = next
        }
        throw Unsettled()
    }

    /// What `content` draws on its own.
    static func image<Content: View>(_ content: Content, scheme: ColorScheme = .light, size: CGSize? = nil) throws -> NSBitmapImageRep {
        try image(of: view(content, scheme: scheme), size: size)
    }

    /// A window no one sees: transparent, deaf to the mouse, out of the Window menu, and ordered in, so AppKit counts
    /// it as up. The window exists before its content: given its content at creation, a window loses the title
    /// SwiftUI bridges into it first.
    static func unseenWindow(_ content: NSViewController) -> NSWindow {
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 480, height: 320),
                              styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.alphaValue = 0
        window.ignoresMouseEvents = true
        window.isExcludedFromWindowsMenu = true
        window.contentViewController = content
        window.orderFront(nil)
        return window
    }

    /// Presses Return or Esc in `window` as the keyboard does: the SwiftUI button marked .defaultAction or
    /// .cancelAction answers, once a layout pass has registered it, and so does an AppKit button whose key equivalent
    /// is the key. AppKit's default button takes Return in the window's keyDown, which an event never reaches in a
    /// window that is not key, as none is in a test run, and which presses it only once the window has been ordered
    /// to the front as key: the window is ordered so and handed the key there. Whether the key went to a control: a key
    /// equivalent taken, or Return handed to an enabled default button, whose action the caller checks.
    @discardableResult
    static func press(_ key: Key, in window: NSWindow) -> Bool {
        window.contentView?.layoutSubtreeIfNeeded()
        let (characters, code): (String, UInt16) = key == .return ? ("\r", 36) : ("\u{1b}", 53)
        guard let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [],
                                           timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                                           context: nil, characters: characters, charactersIgnoringModifiers: characters,
                                           isARepeat: false, keyCode: code)
        else { return false }
        if window.performKeyEquivalent(with: event) { return true }
        guard key == .return, let button = window.defaultButtonCell, button.isEnabled else { return false }
        window.makeKeyAndOrderFront(nil)
        window.keyDown(with: event)
        return true
    }

    // MARK: Accessibility

    /// SwiftUI draws its checkboxes, buttons and menu pickers itself, with no AppKit control a test could press, and
    /// builds their accessibility tree only once an assistive client asks for it. A query of the app's own process,
    /// which needs no permission, is such a client: after it, `window`'s controls can be pressed and read as VoiceOver
    /// would. Choosing in a menu picker cannot be done this way: pressing one opens its menu. The tree has once come
    /// late in a full run, so the query is made again until `window`'s content has children, for 3 s at most: whether
    /// it did.
    @discardableResult
    static func wakeAccessibility(of window: NSWindow) -> Bool {
        let app = AXUIElementCreateApplication(getpid())
        return eventually(within: 3) {
            var windows: CFTypeRef?
            _ = AXUIElementCopyAttributeValue(app, kAXWindowsAttribute as CFString, &windows)
            window.contentView?.layoutSubtreeIfNeeded()
            return !(window.contentView?.accessibilityChildren() ?? []).isEmpty
        }
    }

    /// The control `label` names in `window`: the element labelled or titled so, or the one after a text that reads
    /// it, as a form row's label stands before a menu picker. AppKit gives its controls' cells as their elements; the
    /// control a cell draws is the one that is pressed and read.
    static func control(_ label: String, in window: NSWindow) -> AnyObject? {
        func control(_ element: AnyObject) -> AnyObject { (element as? NSCell)?.controlView ?? element }
        func flat(_ element: AnyObject) -> [AnyObject] {
            [element] + ((element.accessibilityChildren?() ?? nil) ?? []).flatMap { flat($0 as AnyObject) }
        }
        guard let content = window.contentView else { return nil }
        let elements = flat(content)
        for (index, element) in elements.enumerated() {
            if (element.accessibilityLabel?() ?? nil) == label || (element.accessibilityTitle?() ?? nil) == label {
                return control(element)
            }
            if (element.accessibilityRole?() ?? nil) == .staticText, value(of: element) == label, index + 1 < elements.count {
                return control(elements[index + 1])
            }
        }
        return nil
    }

    /// Presses the control `label` names, an AppKit button as the mouse clicks it; whether it took the press, which a
    /// shut control refuses. Then the run loop turns, unless `settling` is false: then what the press did is what its
    /// action did before it returned.
    @discardableResult
    static func press(_ label: String, in window: NSWindow, settling: Bool = true) -> Bool {
        let found = control(label, in: window)
        let pressed: Bool
        if let button = found as? NSButton {
            pressed = button.isEnabled
            if pressed { button.performClick(nil) }
        } else {
            pressed = found?.accessibilityPerformPress?() ?? false
        }
        if settling { spin(0.05) }
        return pressed
    }

    /// Whether the control `label` names is open; nil when there is none.
    static func isOpen(_ label: String, in window: NSWindow) -> Bool? {
        control(label, in: window)?.isAccessibilityEnabled?()
    }

    /// What the control `label` names shows: "0" or "1" for a checkbox, the choice for a menu picker.
    static func value(_ label: String, in window: NSWindow) -> String? {
        guard let found = control(label, in: window) else { return nil }
        return value(of: found) ?? (found as? NSControl)?.cell.flatMap { value(of: $0) }
    }

    /// Every static text `window`'s content reads out, once wakeAccessibility has built the tree.
    static func texts(in window: NSWindow) -> [String] {
        func walk(_ element: AnyObject) -> [String] {
            let own = (element.accessibilityRole?() ?? nil) == .staticText ? value(of: element).map { [$0] } ?? [] : []
            return own + ((element.accessibilityChildren?() ?? nil) ?? []).flatMap { walk($0 as AnyObject) }
        }
        return window.contentView.map(walk) ?? []
    }

    private static func value(of element: AnyObject) -> String? {
        (element as? NSObject)?.value(forKey: "accessibilityValue").map { "\($0)" }
    }

    // MARK: AppKit controls

    /// Chooses the item at `index` in `list` as the mouse does: the item is selected and the list sends its action.
    static func choose(_ index: Int, in list: NSPopUpButton) {
        list.selectItem(at: index)
        list.sendAction(list.action, to: list.target)
    }

    /// Types `text` into `field` as the keyboard does: the field takes the text and its delegate hears of the change.
    static func type(_ text: String, into field: NSTextField) {
        field.stringValue = text
        NotificationCenter.default.post(name: NSControl.textDidChangeNotification, object: field)
    }

    /// Whether `condition` holds within `timeout`, the run loop turning meanwhile: what SwiftUI bridges into a window
    /// arrives a few turns later. A static member, so that it is not taken for the test classes' own `eventually`.
    static func eventually(within timeout: TimeInterval = 2, _ condition: () -> Bool) -> Bool {
        let deadline = Date(timeIntervalSinceNow: timeout)
        while !condition() {
            guard Date() < deadline else { return false }
            RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.01))
        }
        return true
    }

    /// Whether `gone` holds within `timeout`: what a test let go of is released in later turns of the run loop, some
    /// on other threads, so the loop turns meanwhile, each turn in a pool of its own, so that what AppKit autoreleases
    /// on the way goes too.
    static func released(within timeout: TimeInterval = 10, _ gone: () -> Bool) -> Bool {
        let deadline = Date(timeIntervalSinceNow: timeout)
        while !gone() {
            guard Date() < deadline else { return false }
            autoreleasepool { RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.05)) }
        }
        return true
    }

    /// Turns the run loop for `seconds`.
    static func spin(_ seconds: TimeInterval) {
        RunLoop.current.run(until: Date(timeIntervalSinceNow: seconds))
    }

    /// Turns the run loop until what was handed to `MainLoop.later` before this call has run, a window it ran modally
    /// included, and says whether it did within `timeout`: the work is run in the order it was handed over.
    static func drainLater(within timeout: TimeInterval = 10) -> Bool {
        var reached = false
        MainLoop.later { reached = true }
        return eventually(within: timeout) { reached }
    }

    /// Runs a transparent window modally, as a question does, until `condition` holds or `timeout` passes, and says
    /// whether it held; the condition is read by a timer that fires in the modal run.
    static func runModally(until condition: @escaping @MainActor () -> Bool, timeout: TimeInterval = 10) -> Bool {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 100, height: 100), styleMask: [.titled], backing: .buffered,
                              defer: false)
        window.alphaValue = 0
        var held = false
        let start = Date()
        RunLoop.main.add(Timer(timeInterval: 0.05, repeats: true) { timer in
            MainActor.assumeIsolated {
                held = condition()
                guard held || Date().timeIntervalSince(start) > timeout else { return }
                timer.invalidate()
                NSApp.abortModal()
            }
        }, forMode: .common)
        NSApp.runModal(for: window)
        window.orderOut(nil)
        return held
    }

    /// Runs `body`, which runs a window modally, with `action` done to the modal window 0.2 s after it is up. A window
    /// not up within 5 s, or a run that does not end within 5 s of the action, fails the test, and the run is aborted.
    /// The times count from the window, not from the call, and the timer watching for it fires in the modal run's mode
    /// too (.common).
    static func whileModal(_ action: @escaping @MainActor (NSWindow) -> Void, run body: () -> Void) {
        let called = Date()
        var up: Date?
        var acted = false
        let watch = Timer(timeInterval: 0.05, repeats: true) { timer in
            MainActor.assumeIsolated {
                guard let window = NSApp.modalWindow else {
                    if up == nil, Date().timeIntervalSince(called) > 5 { XCTFail("no modal window"); timer.invalidate() }
                    return
                }
                let since = up ?? Date()
                up = since
                if !acted, Date().timeIntervalSince(since) >= 0.2 {
                    acted = true
                    action(window)
                } else if Date().timeIntervalSince(since) > 5.2 {
                    XCTFail("the modal run did not end")
                    timer.invalidate()
                    NSApp.abortModal()
                }
            }
        }
        RunLoop.main.add(watch, forMode: .common)
        defer { watch.invalidate() }
        body()
    }

    /// Whether two images have the same size and pixels.
    static func same(_ image: NSBitmapImageRep, _ other: NSBitmapImageRep) -> Bool {
        guard image.pixelsWide == other.pixelsWide, image.pixelsHigh == other.pixelsHigh,
              image.bytesPerRow == other.bytesPerRow, image.bitsPerPixel == other.bitsPerPixel,
              let bytes = image.bitmapData, let otherBytes = other.bitmapData
        else { return false }
        return memcmp(bytes, otherBytes, image.bytesPerRow * image.pixelsHigh) == 0
    }

    private static func draw(_ host: NSView, size: CGSize?) throws -> NSBitmapImageRep {
        host.frame = CGRect(origin: .zero, size: size ?? host.fittingSize)
        host.layoutSubtreeIfNeeded()
        guard let image = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { throw NothingDrawn() }
        host.cacheDisplay(in: host.bounds, to: image)
        return image
    }
}

extension XCTestCase {
    /// The same size and pixels; on a difference both images are attached to the result.
    @MainActor
    func assertSameImage(_ image: NSBitmapImageRep, _ expected: NSBitmapImageRep, _ message: String,
                         file: StaticString = #filePath, line: UInt = #line) {
        guard !Hosting.same(image, expected) else { return }
        for (name, rep) in [("drawn", image), ("expected", expected)] {
            if let png = rep.representation(using: .png, properties: [:]) {
                let attachment = XCTAttachment(data: png, uniformTypeIdentifier: "public.png")
                attachment.name = "\(message) (\(name))"
                add(attachment)
            }
        }
        XCTFail("\(message): the images differ", file: file, line: line)
    }
}
