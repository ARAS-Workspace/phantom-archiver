import XCTest
@testable import PhantomArchiver

/// Create Archive's rules, without its window: the choices each format takes, the file that will be written following
/// the format and the SFX choice, the hint, and what Create comes to, the choices remembered in a store of the class's
/// own and never in the user's settings.
@MainActor
final class CompressFormModelTests: XCTestCase {
    private let suiteName = "Phantom-ArchiverTests-CompressFormModelTests"
    private var store: PrefsStore!

    override func setUpWithError() throws {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defaults.removePersistentDomain(forName: suiteName)
        store = PrefsStore(defaults: defaults, rar: .standIn(available: false))
    }

    override func tearDown() {
        store.defaults.removePersistentDomain(forName: suiteName)
        store = nil
    }

    /// A form of `format` for `path`, not one started from the choices an earlier Create made, the RAR tool there or not and
    /// its request answered by `ensure`.
    private func model(_ path: String = "/a/x.zip", _ format: ArchiveFormat = .zip, rar: Bool = true,
                       ensure: @escaping () -> Bool = { true }) -> CompressFormModel {
        var options = CompressOptions(archivePath: path)
        options.format = format
        store.createChoices = nil
        return CompressFormModel(options: options, itemCount: 3, store: store, rar: .standIn(available: rar, ensure: ensure))
    }

    func testItStartsFromTheOptionsGiven() {
        var options = CompressOptions(archivePath: "/a/x.rar")
        options.format = .rar5
        options.level = 5
        options.sfx = true
        options.solid = true
        options.recoveryRecord = true
        options.encryptNames = true
        options.deleteAfter = true
        let model = CompressFormModel(options: options, itemCount: 1234, store: store, rar: .standIn(available: true))
        XCTAssertEqual(model.path, "/a/x.sfx", "the file rar writes for a self-extracting archive")
        XCTAssertEqual(model.itemCount, 1234)
        XCTAssertEqual(model.level, 5)
        XCTAssertTrue(model.sfx && model.solid && model.recoveryRecord && model.encryptNames && model.deleteAfter)
        XCTAssertEqual(model.password, "")
        XCTAssertEqual(model.volumeSize, "")
    }

    /// Each format's choices, written out: level, password, solid, recovery record, SFX, volumes.
    func testTheChoicesEachFormatTakes() {
        let expected: [ArchiveFormat: [Bool]] = [
            .rar5: [true, true, true, true, true, true],
            .sevenZip: [true, true, true, false, false, true],
            .zip: [true, true, false, false, false, true],
            .tar: [false, false, false, false, false, false],
            .tgz: [true, false, false, false, false, false],
            .txz: [true, false, false, false, false, false],
            .tbz2: [true, false, false, false, false, false],
        ]
        let model = model()
        for format in ArchiveFormat.allCases {
            model.format = format
            let takes = [model.takesLevel, model.takesPassword, model.takesSolid, model.takesRecoveryRecord, model.takesSfx,
                         model.takesVolumes]
            XCTAssertEqual(takes, expected[format], "\(format)")
        }
    }

    /// Names are encrypted with the password: RAR and 7z take the choice once there is one, the others never.
    func testEncryptingNamesWaitsForAPassword() {
        let model = model()
        for format in ArchiveFormat.allCases {
            model.format = format
            model.password = ""
            XCTAssertFalse(model.takesEncryptNames, "\(format) without a password")
            model.password = "secret"
            XCTAssertEqual(model.takesEncryptNames, format == .rar5 || format == .sevenZip, "\(format)")
        }
    }

    func testThePathFollowsTheFormatAndTheSfxChoice() {
        let model = model("/a/x.zip", .zip)
        model.format = .rar5
        XCTAssertEqual(model.path, "/a/x.rar")
        model.sfx = true
        XCTAssertEqual(model.path, "/a/x.sfx")
        model.format = .sevenZip
        XCTAssertEqual(model.path, "/a/x.7z", "a 7z is never self-extracting")
        model.format = .tgz
        XCTAssertEqual(model.path, "/a/x.tar.gz")
        model.format = .rar5
        XCTAssertEqual(model.path, "/a/x.sfx", "the SFX choice comes back with RAR")
        model.sfx = false
        XCTAssertEqual(model.path, "/a/x.rar")
        model.path = "  /b/y.rar  "
        model.format = .zip
        XCTAssertEqual(model.path, "/b/y.zip", "trimmed")
        model.path = "   "
        model.format = .sevenZip
        XCTAssertEqual(model.path, "   ", "an empty path stays as it is")
    }

    func testTheHintNamesTheFormatAndAMissingRarTool() {
        let model = model()
        let hints: [ArchiveFormat: String] = [
            .rar5: "format_hint_rar5", .sevenZip: "format_hint_7z", .zip: "format_hint_zip", .tar: "format_hint_tar",
            .tgz: "format_hint_tar_compressed", .txz: "format_hint_tar_compressed", .tbz2: "format_hint_tar_compressed",
        ]
        for (format, key) in hints {
            model.format = format
            XCTAssertEqual(model.hint(loc), loc.t(key), "\(format)")
        }
        let withoutRar = self.model("/a/x.rar", .rar5, rar: false)
        XCTAssertEqual(withoutRar.hint(loc), loc.t("format_hint_rar_tool_required"))
    }

    /// RAR's name says when it needs the tool; TAR's says it does not compress, both in the language asked for, not
    /// the app's; the others are their own names.
    func testTheFormatsNames() {
        let model = model()
        let withoutRar = self.model(rar: false)
        let other = LocalizationManager.preview(loc.current == .tr ? .en : .tr)
        XCTAssertEqual(model.title(of: .rar5, other), "RAR 5")
        XCTAssertEqual(withoutRar.title(of: .rar5, other), other.t("format_rar5"))
        XCTAssertEqual(model.title(of: .tar, other), other.t("format_tar"))
        XCTAssertNotEqual(other.t("format_tar"), loc.t("format_tar"))
        let names: [ArchiveFormat: String] = [.sevenZip: "7z", .zip: "ZIP", .tgz: "TAR.GZ", .txz: "TAR.XZ", .tbz2: "TAR.BZ2"]
        for (format, name) in names { XCTAssertEqual(withoutRar.title(of: format, loc), name) }
    }

    // MARK: Create

    func testCreateWantsAPath() {
        let model = model { XCTFail("the RAR tool was asked for"); return true }
        model.path = "  "
        XCTAssertEqual(model.create(), .noPath)
    }

    /// The RAR tool is asked for only when the format is RAR, and a missing one keeps the window open.
    func testCreateAsksForTheRarToolOnlyForRar() {
        var asked = 0
        let rar = model("/a/x.rar", .rar5) { asked += 1; return false }
        XCTAssertEqual(rar.create(), .noRarTool)
        XCTAssertEqual(asked, 1)
        let zip = model { asked += 1; return false }
        guard case .create = zip.create() else { return XCTFail("not created") }
        XCTAssertEqual(asked, 1)
    }

    /// Passwords that differ are questioned where the format takes a password; a TAR has none to compare.
    func testCreateWantsThePasswordsToMatch() {
        let zip = model()
        zip.password = "one"
        zip.passwordRepeat = "two"
        XCTAssertEqual(zip.create(), .passwordsDiffer)
        let tar = model("/a/x.tar", .tar)
        tar.password = "one"
        tar.passwordRepeat = "two"
        guard case .create(let chosen) = tar.create() else { return XCTFail("not created") }
        XCTAssertNil(chosen.password, "a TAR takes no password")
    }

    /// The options keep only what the format takes: no password when it is empty, no split, solid archive or recovery
    /// record where the format has none, the path and the split size trimmed.
    /// Create refuses what the format cannot take before the window closes, and remembers nothing then: a ZIP password
    /// beyond printable ASCII or past 99 characters, a RAR password whose 127 scalars count past 127, and a split size
    /// that is no size (rar reads sizes its own way, 1.5m among them). The window closed first and the choices were
    /// lost to an error from the operation.
    func testCreateRefusesWhatTheFormatCannotTake() {
        let zip = model()
        zip.password = "Şifre123"
        zip.passwordRepeat = "Şifre123"
        XCTAssertEqual(zip.create(), .refused(loc.t("zip_password_not_ascii")))
        zip.password = String(repeating: "a", count: 100)
        zip.passwordRepeat = zip.password
        XCTAssertEqual(zip.create(), .refused(loc.t("zip_password_too_long")))
        let rar = model("/a/x.rar", .rar5)
        rar.password = String(repeating: "😀", count: 127)
        rar.passwordRepeat = rar.password
        XCTAssertEqual(rar.create(), .refused(loc.t("rar_password_emoji_counted_twice")))
        let split = model("/a/x.7z", .sevenZip)
        split.volumeSize = "100X"
        XCTAssertEqual(split.create(), .refused(loc.t("compress_invalid_volume_size", "100X")))
        XCTAssertNil(store.defaults.object(forKey: "DefaultFormat"), "remembered without creating")
        split.volumeSize = "100M"
        guard case .create(let chosen) = split.create() else { return XCTFail("not created") }
        XCTAssertEqual(chosen.volumeSize, "100M")
        let rarSplit = model("/a/x.rar", .rar5)
        rarSplit.volumeSize = "1.5m"
        guard case .create = rarSplit.create() else { return XCTFail("a size of rar's own was refused") }
    }

    func testCreateKeepsWhatTheFormatTakes() throws {
        let zip = model()
        zip.path = " /a/y "
        zip.level = 5
        zip.password = ""
        zip.solid = true
        zip.recoveryRecord = true
        zip.sfx = true
        zip.deleteAfter = true
        zip.volumeSize = " 100m "
        var expected = CompressOptions(archivePath: "/a/y.zip")
        expected.format = .zip
        expected.level = 5
        expected.deleteAfter = true
        expected.volumeSize = "100m"
        XCTAssertEqual(zip.create(), .create(expected))

        let sevenZip = model("/a/x.7z", .sevenZip)
        sevenZip.password = "secret"
        sevenZip.passwordRepeat = "secret"
        sevenZip.encryptNames = true
        sevenZip.solid = true
        sevenZip.volumeSize = "   "
        guard case .create(let chosen) = sevenZip.create() else { return XCTFail("not created") }
        XCTAssertEqual(chosen.password, "secret")
        XCTAssertTrue(chosen.encryptNames && chosen.solid)
        XCTAssertNil(chosen.volumeSize, "no split for a blank size")

        let tar = model("/a/x.tar", .tar)
        tar.volumeSize = "4g"
        tar.encryptNames = true
        guard case .create(let packed) = tar.create() else { return XCTFail("not created") }
        XCTAssertNil(packed.volumeSize)
        XCTAssertFalse(packed.encryptNames)
    }

    func testASelfExtractingRarIsCreatedAsSfx() {
        let rar = model("/a/x.rar", .rar5)
        rar.sfx = true
        rar.recoveryRecord = true
        guard case .create(let chosen) = rar.create() else { return XCTFail("not created") }
        XCTAssertEqual(chosen.archivePath, "/a/x.sfx")
        XCTAssertTrue(chosen.sfx && chosen.recoveryRecord)
    }

    /// The choices the next Create Archive starts from go to the model's store, and only once it creates; the user's
    /// settings stay as they were.
    func testCreateRemembersTheChoicesInItsStore() throws {
        let keys = ["DefaultFormat", "DefaultLevel", "DefaultSolid", "DefaultRecovery", "CreateArchiveFormat", "CreateArchiveLevel",
                    "CreateArchiveSolid", "CreateArchiveRecovery"]
        let user = Prefs.defaults.dictionaryRepresentation().filter { keys.contains($0.key) }
        let rar = model("/a/x.rar", .rar5)
        rar.level = 1
        rar.solid = true
        rar.recoveryRecord = true
        rar.password = "a"
        XCTAssertEqual(rar.create(), .passwordsDiffer)
        XCTAssertNil(store.createChoices, "remembered without creating")
        rar.passwordRepeat = "a"
        guard case .create = rar.create() else { return XCTFail("not created") }
        XCTAssertEqual(store.createChoices, PrefsStore.CreateChoices(format: .rar5, level: 1, solid: true, recoveryRecord: true))
        for key in ["DefaultFormat", "DefaultLevel", "DefaultSolid", "DefaultRecovery"] {
            XCTAssertNil(store.defaults.object(forKey: key), "\(key): the quick compression defaults changed")
        }
        let after = Prefs.defaults.dictionaryRepresentation().filter { keys.contains($0.key) }
        XCTAssertEqual(NSDictionary(dictionary: after), NSDictionary(dictionary: user), "the user's settings changed")
    }

    /// The form starts from the choices Create Archive made last, the file to write following their format, and from
    /// the options given when there are none.
    func testTheFormStartsFromTheLastChoices() {
        store.createChoices = PrefsStore.CreateChoices(format: .sevenZip, level: 1, solid: true, recoveryRecord: true)
        var options = CompressOptions(archivePath: "/a/photos.zip")
        options.format = .zip
        let model = CompressFormModel(options: options, itemCount: 3, store: store, rar: .standIn(available: true))
        XCTAssertEqual(model.format, .sevenZip)
        XCTAssertEqual(model.level, 1)
        XCTAssertTrue(model.solid)
        XCTAssertTrue(model.recoveryRecord)
        XCTAssertEqual(model.path, "/a/photos.7z")
    }
}
