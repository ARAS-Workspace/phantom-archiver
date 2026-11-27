import AppKit
import XCTest
@testable import PhantomArchiver

/// Create Archive's window, run modally and unseen: Return creates with the choices made, which are remembered in a
/// store of the class's own; without a path it beeps and stays, with passwords that differ it asks and stays; Esc and
/// the close button cancel; its fields, checkboxes and lists write to the model, what the format does not take is shut,
/// the lists show the model's choices, and Browse… asks for a save panel. Its AppKit controls are pressed and read
/// through accessibility, as VoiceOver reads them, and its lists chosen in as the mouse chooses.
@MainActor
final class CompressWindowTests: XCTestCase {
    private let suiteName = "Phantom-ArchiverTests-CompressWindowTests"
    private var store: PrefsStore!
    private var beeps = 0

    override func setUpWithError() throws {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defaults.removePersistentDomain(forName: suiteName)
        store = PrefsStore(defaults: defaults, rar: .standIn(available: true))
        beeps = 0
    }

    override func tearDown() {
        store.defaults.removePersistentDomain(forName: suiteName)
        store = nil
    }

    private func model(_ path: String = "/a/x.zip", _ format: ArchiveFormat = .zip,
                       ensure: @escaping () -> Bool = { true }) -> CompressFormModel {
        var options = CompressOptions(archivePath: path)
        options.format = format
        let model = CompressFormModel(options: options, itemCount: 2, store: store, rar: .standIn(available: true, ensure: ensure))
        model.beep = { [unowned self] in beeps += 1 }
        return model
    }

    /// What the window returned, once `action` has been done to it, if its run ended by itself.
    private func run(_ model: CompressFormModel, _ action: @escaping @MainActor (NSWindow) -> Void) -> CompressOptions?? {
        var returned: CompressOptions??
        Hosting.whileModal(action, run: { returned = .some(CompressWindow.run(model)) })
        return returned
    }

    func testReturnCreatesWithTheChoicesMade() {
        let model = model("/a/x.7z", .sevenZip)
        model.level = 5
        model.solid = true
        var expected = CompressOptions(archivePath: "/a/x.7z")
        expected.format = .sevenZip
        expected.level = 5
        expected.solid = true
        XCTAssertEqual(run(model) { XCTAssertTrue(Hosting.press(.return, in: $0)) }, .some(expected))
        XCTAssertEqual(store.createChoices, PrefsStore.CreateChoices(format: .sevenZip, level: 5, solid: true, recoveryRecord: false))
        XCTAssertNil(store.defaults.object(forKey: "DefaultFormat"), "the quick compression defaults changed")
    }

    /// Without a path Create beeps and the window stays, until Esc.
    func testWithoutAPathCreateBeepsAndStays() {
        let model = model()
        model.path = "  "
        let returned = run(model) { window in
            Hosting.press(.return, in: window)
            XCTAssertTrue(NSApp.modalWindow === window, "the window went")
            Hosting.press(.escape, in: window)
        }
        XCTAssertEqual(returned.map { $0 == nil }, true)
        XCTAssertEqual(beeps, 1)
        XCTAssertNil(store.defaults.object(forKey: "DefaultFormat"))
    }

    /// Passwords that differ are questioned (PHANTOM_ARCHIVER_DEBUG_CONFIRM prints the error) and the window stays.
    func testPasswordsThatDifferAreQuestioned() {
        setDebugAnswers()
        defer { clearDebugAnswers() }
        let model = model()
        model.password = "one"
        model.passwordRepeat = "two"
        var returned: CompressOptions??
        let output = printed {
            returned = run(model) { window in
                Hosting.press(.return, in: window)
                XCTAssertTrue(NSApp.modalWindow === window, "the window went")
                Hosting.press(.escape, in: window)
            }
        }
        XCTAssertTrue(output.contains(loc.t("compress_password_mismatch_title")), output)
        XCTAssertEqual(returned.map { $0 == nil }, true)
    }

    /// A choice the format cannot take is told with the window still up, which then takes another try.
    func testAChoiceTheFormatCannotTakeIsToldWithTheWindowUp() {
        setDebugAnswers()
        defer { clearDebugAnswers() }
        let model = model()
        model.password = "Şifre123"
        model.passwordRepeat = "Şifre123"
        var returned: CompressOptions??
        let output = printed {
            returned = run(model) { window in
                Hosting.press(.return, in: window)
                XCTAssertTrue(NSApp.modalWindow === window, "the window went")
                Hosting.press(.escape, in: window)
            }
        }
        XCTAssertTrue(output.contains("\(loc.t("compress_settings_title")): \(loc.t("zip_password_not_ascii"))"), output)
        XCTAssertEqual(returned.map { $0 == nil }, true)
    }

    /// RAR asks for the RAR tool on Create, and the window stays while it is missing.
    func testRarAsksForTheToolAndStaysWithoutIt() {
        setDebugAnswers()
        defer { clearDebugAnswers() }
        var asked = 0
        let model = model("/a/x.rar", .rar5) { asked += 1; return false }
        let returned = run(model) { window in
            Hosting.press(.return, in: window)
            XCTAssertTrue(NSApp.modalWindow === window, "the window went")
            Hosting.press(.escape, in: window)
        }
        XCTAssertEqual(returned.map { $0 == nil }, true)
        XCTAssertEqual(asked, 1)
    }

    /// The form draws in the language of the manager it is given, whatever the app's: the hint and the formats' names
    /// read no text from the app's own manager.
    func testTheFormDrawsInTheLanguageItIsGiven() throws {
        let language = loc.current
        let saved = Prefs.defaults.object(forKey: LocalizationManager.defaultsKey)
        defer {
            loc.current = language
            Prefs.defaults.set(saved, forKey: LocalizationManager.defaultsKey)
        }
        let turkish = LocalizationManager.preview(.tr)
        var drawn: [NSBitmapImageRep] = []
        for app in [LocalizationManager.Language.en, .tr] {
            loc.current = app
            let tar = PreviewFixtures.form("/a/x.tar", .tar, rar: false)
            drawn.append(try Hosting.image(of: CompressFormController(model: tar, localization: turkish).view))
        }
        assertSameImage(drawn[0], drawn[1], "the form read the app's language")
    }

    func testEscCancels() {
        XCTAssertEqual(run(model()) { _ = Hosting.press(.escape, in: $0) }.map { $0 == nil }, true)
    }

    /// The close button cancels, as Esc does. It once took the window off the screen and left the app in its modal run,
    /// with no window to answer.
    func testTheCloseButtonCancels() {
        XCTAssertEqual(run(model()) { $0.performClose(nil) }.map { $0 == nil }, true)
    }

    func testTheWindowIsTitledInTheAppsLanguage() throws {
        let window = CompressWindow.make(model())
        defer { window.close() }
        XCTAssertEqual(window.window?.title, loc.t("compress_title"))
        XCTAssertTrue(try XCTUnwrap(window.window).styleMask.contains(.closable))
    }

    // MARK: Controls

    /// A form window up and unseen.
    private func shown(_ model: CompressFormModel) throws -> (HostedAppKit<CompressFormModel>, NSWindow) {
        let host = CompressWindow.make(model)
        host.present(.window)
        Hosting.spin(0.2)
        return (host, try XCTUnwrap(host.window))
    }

    /// The text fields write to the model as they are typed in: the path, the passwords and the split size.
    func testTheFieldsWriteToTheModel() throws {
        let model = model()
        let (host, window) = try shown(model)
        defer { host.dismiss() }
        XCTAssertTrue(Hosting.texts(in: window).contains(loc.t("compress_item_count", 2)), "the items are not counted")
        let fields = textFields(in: try XCTUnwrap(window.contentView))
        XCTAssertEqual(fields.count, 4, "the path, the password twice and the split size")
        for (field, text) in zip(fields, ["/b/y.zip", "one", "two", "100m"]) {
            field.stringValue = text
            field.delegate?.controlTextDidChange?(Notification(name: NSControl.textDidChangeNotification, object: field))
        }
        Hosting.spin(0.1)
        XCTAssertEqual([model.path, model.password, model.passwordRepeat, model.volumeSize], ["/b/y.zip", "one", "two", "100m"])
    }

    /// The checkboxes write to the model; the SFX one renames the archive, as rar writes a self-extracting one .sfx.
    func testTheCheckboxesWriteToTheModel() throws {
        let model = model("/a/x.rar", .rar5)
        model.password = "secret"
        let (host, window) = try shown(model)
        defer { host.dismiss() }
        for key in ["compress_encrypt_names", "compress_solid", "compress_recovery_record", "compress_delete_sources"] {
            XCTAssertTrue(Hosting.press(loc.t(key), in: window), key)
        }
        XCTAssertTrue(model.encryptNames && model.solid && model.recoveryRecord && model.deleteAfter)
        XCTAssertTrue(Hosting.press(loc.t("compress_sfx"), in: window))
        XCTAssertEqual(model.path, "/a/x.sfx")
        XCTAssertTrue(Hosting.press(loc.t("compress_sfx"), in: window))
        XCTAssertEqual(model.path, "/a/x.rar")
    }

    /// The archive's row and the fields line up at the right margin, 20 points in, in either language, whatever the
    /// length of its labels.
    func testTheRowsLineUpAtTheRightMargin() throws {
        let suite = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        for language in LocalizationManager.Language.allCases {
            let manager = LocalizationManager.preview(language, defaults: suite)
            let host = HostedAppKit(model: model(), spec: WindowSpec(chrome: .appKit(title: { _ in "" })), localization: manager) {
                CompressFormController(model: $0, localization: $1)
            }
            host.present(.window)
            defer { host.dismiss() }
            let window = try XCTUnwrap(host.window)
            let content = try XCTUnwrap(window.contentView)
            content.layoutSubtreeIfNeeded()
            let place = { (view: NSView) in content.convert(view.alignmentRect(forFrame: view.frame), from: view.superview) }
            let browse = try XCTUnwrap(Hosting.control(manager.t("compress_browse"), in: window) as? NSView)
            let fields = textFields(in: content)
            XCTAssertEqual(place(browse).maxX, content.bounds.width - 20, accuracy: 1, "\(language): Browse… is not at the right margin")
            XCTAssertEqual(place(browse).minX - place(fields[0]).maxX, 8, accuracy: 1, "\(language): the path does not reach Browse…")
            for field in fields.dropFirst() {
                XCTAssertEqual(place(field).maxX, place(browse).maxX, accuracy: 1, "\(language): a field ends apart from the archive's row")
            }
        }
    }

    /// The fields and boxes show what the model holds when the window comes up.
    func testTheFieldsAndBoxesShowTheModel() throws {
        let model = model("/a/x.rar", .rar5)
        model.password = "secret"
        model.volumeSize = "100m"
        model.solid = true
        model.deleteAfter = true
        let (host, window) = try shown(model)
        defer { host.dismiss() }
        XCTAssertEqual(textFields(in: try XCTUnwrap(window.contentView)).map(\.stringValue), ["/a/x.rar", "secret", "", "100m"])
        let boxes = ["compress_solid", "compress_recovery_record", "compress_delete_sources"]
        XCTAssertEqual(boxes.map { Hosting.value(loc.t($0), in: window) }, ["1", "0", "1"])
    }

    /// Browse… asks for a save panel that starts in the archive's folder with its name; cancelled, it leaves the path
    /// as it was.
    func testBrowseAsksForASavePanel() throws {
        let model = model()
        let (host, window) = try shown(model)
        defer { host.dismiss() }
        let screen = UnseenScreen()
        withPrompter(screen) { XCTAssertTrue(Hosting.press(loc.t("compress_browse"), in: window)) }
        XCTAssertEqual(screen.reached, [
            .choose(Panel(kind: .save, title: loc.t("compress_save_panel_title"), directory: URL(fileURLWithPath: "/a"), name: "x.zip")),
        ])
        XCTAssertEqual(model.path, "/a/x.zip")
    }

    /// What a format does not take is shut: a TAR has no level, password, split, solid archive, recovery record or SFX;
    /// a RAR has them all, names waiting for a password. Deleting the files afterwards is open for every format.
    func testWhatAFormatDoesNotTakeIsShut() throws {
        let labels = ["compress_label_level", "compress_encrypt_names", "compress_solid", "compress_recovery_record", "compress_sfx",
                      "compress_delete_sources"]
        let expected: [(ArchiveFormat, [Bool])] = [(.tar, [false, false, false, false, false, true]),
                                                   (.rar5, [true, false, true, true, true, true])]
        for (format, open) in expected {
            let (host, window) = try shown(model("/a/x.\(format.ext)", format))
            defer { host.dismiss() }
            XCTAssertEqual(labels.map { Hosting.isOpen(loc.t($0), in: window) }, open, "\(format)")
            let fields = textFields(in: try XCTUnwrap(window.contentView))
            XCTAssertEqual(fields.map(\.isEnabled), [true, format != .tar, format != .tar, format != .tar], "\(format)")
        }
    }

    /// The format and level lists show the model's choices, and follow them.
    func testTheListsShowTheModelsChoices() throws {
        let model = model()
        let (host, window) = try shown(model)
        defer { host.dismiss() }
        let format = loc.t("compress_label_format"), level = loc.t("compress_label_level")
        XCTAssertEqual(Hosting.value(format, in: window), "ZIP")
        XCTAssertEqual(Hosting.value(level, in: window), loc.t("level_normal"))
        model.format = .sevenZip
        model.level = 5
        Hosting.spin(0.1)
        XCTAssertEqual(Hosting.value(format, in: window), "7z")
        XCTAssertEqual(Hosting.value(level, in: window), loc.t("level_best"))
    }

    /// What is chosen in the format and level lists reaches the model, the archive's name following the format.
    func testChoosingInTheListsWritesToTheModel() throws {
        let model = model()
        let (host, window) = try shown(model)
        defer { host.dismiss() }
        let lists = popUps(in: try XCTUnwrap(window.contentView))
        XCTAssertEqual(lists.count, 2, "the format and the level")
        Hosting.choose(try XCTUnwrap(ArchiveFormat.allCases.firstIndex(of: .sevenZip)), in: lists[0])
        Hosting.choose(5, in: lists[1])
        XCTAssertEqual(model.format, .sevenZip)
        XCTAssertEqual(model.level, 5)
        XCTAssertEqual(model.path, "/a/x.7z")
        XCTAssertTrue(Hosting.eventually { self.textFields(in: window.contentView ?? NSView()).first?.stringValue == "/a/x.7z" },
                      "the path field kept the old name")
        XCTAssertTrue(Hosting.texts(in: window).contains(model.hint(loc)), "the hint is not the format's")
    }

    /// The window's lists, top to bottom.
    private func popUps(in view: NSView) -> [NSPopUpButton] {
        let own = (view as? NSPopUpButton).map { [$0] } ?? []
        return own + view.subviews.flatMap(popUps).sorted { $0.convert(NSPoint.zero, to: nil).y > $1.convert(NSPoint.zero, to: nil).y }
    }

    /// The window's text fields that take typing, top to bottom.
    private func textFields(in view: NSView) -> [NSTextField] {
        let own = (view as? NSTextField).flatMap { $0.isEditable ? [$0] : nil } ?? []
        return own + view.subviews.flatMap(textFields).sorted { $0.convert(NSPoint.zero, to: nil).y > $1.convert(NSPoint.zero, to: nil).y }
    }

    /// The path chosen in Browse's save panel replaces the archive's (PHANTOM_ARCHIVER_DEBUG_CHOOSE answers the panel).
    func testBrowseTakesThePathChosen() {
        setDebugAnswers()
        defer { clearDebugAnswers() }
        let model = model()
        withEnvironment([.choose: "/b/çıktı.zip"]) {
            XCTAssertEqual(printed { model.browse() }, "choose \(loc.t("compress_save_panel_title"))\n")
        }
        XCTAssertEqual(model.path, "/b/çıktı.zip")
    }

    /// The name chosen in the panel sets the format when its extension names one, takes the format's extension when it
    /// has none, and a file that is there gives way to the next free name, as an archive is never written over. A name
    /// typed as .7z was written as the format chosen before, and a file the panel had agreed to replace was asked about
    /// again after Create.
    func testBrowseFollowsTheNameChosen() throws {
        setDebugAnswers()
        defer { clearDebugAnswers() }
        let workspace = try Workspace()
        let model = model()
        withEnvironment([.choose: workspace.path("Photos.7z")]) { _ = printed { model.browse() } }
        XCTAssertEqual(model.format, .sevenZip)
        XCTAssertEqual(model.path, workspace.path("Photos.7z"))
        try Data().write(to: workspace.url("Taken.zip"))
        withEnvironment([.choose: workspace.path("Taken.zip")]) { _ = printed { model.browse() } }
        XCTAssertEqual(model.format, .zip)
        XCTAssertEqual(model.path, workspace.path("Taken 2.zip"))
        withEnvironment([.choose: workspace.path("plain")]) { _ = printed { model.browse() } }
        XCTAssertEqual(model.path, workspace.path("plain.zip"))
    }
}
