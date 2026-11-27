import AppKit

/// @witness PrefsTests
/// @witness PrefsStoreTests.testPrefsIsTheAppsStore
enum Prefs {
    /// @witness PrefsStoreTests.testATestRunKeepsItsSettingsApartFromTheUsers
    static let defaults = UnseenWindows.isOn ? UserDefaults(suiteName: "Phantom-ArchiverTests-Host") ?? .standard : .standard
    static let store = PrefsStore()

    static var defaultFormat: ArchiveFormat { store.defaultFormat }
    static var defaultLevel: Int { store.defaultLevel }
    static var solid: Bool { store.solid }
    static var recoveryRecord: Bool { store.recoveryRecord }
    static var revealAfterExtract: Bool { store.revealAfterExtract }
    static var revealAfterCompress: Bool { store.revealAfterCompress }
    static var checkUpdates: Bool { store.checkUpdates }
}

/// @witness PrefsStoreTests
final class PrefsStore {
    let defaults: UserDefaults
    private let rar: RarToolService

    init(defaults: UserDefaults = Prefs.defaults, rar: RarToolService = .installed) {
        self.defaults = defaults
        self.rar = rar
    }

    var defaultFormat: ArchiveFormat {
        get {
            let fallback: ArchiveFormat = rar.available() ? .rar5 : .zip
            guard defaults.object(forKey: "DefaultFormat") != nil,
                  let f = ArchiveFormat(rawValue: defaults.integer(forKey: "DefaultFormat")) else { return fallback }
            return f
        }
        set { defaults.set(newValue.rawValue, forKey: "DefaultFormat") }
    }
    var defaultLevel: Int {
        get {
            defaults.object(forKey: "DefaultLevel") == nil ? 3 : CompressionLevel.nearest(defaults.integer(forKey: "DefaultLevel")).rawValue
        }
        set { defaults.set(newValue, forKey: "DefaultLevel") }
    }
    var solid: Bool { get { defaults.bool(forKey: "DefaultSolid") } set { defaults.set(newValue, forKey: "DefaultSolid") } }
    var recoveryRecord: Bool {
        get { defaults.bool(forKey: "DefaultRecovery") }
        set { defaults.set(newValue, forKey: "DefaultRecovery") }
    }

    struct CreateChoices: Equatable {
        var format: ArchiveFormat
        var level: Int
        var solid: Bool
        var recoveryRecord: Bool
    }

    /// @witness PrefsStoreTests.testCreateArchivesChoicesAreKeptApart
    var createChoices: CreateChoices? {
        get {
            guard defaults.object(forKey: "CreateArchiveFormat") != nil,
                  let format = ArchiveFormat(rawValue: defaults.integer(forKey: "CreateArchiveFormat")) else { return nil }
            return CreateChoices(format: format, level: CompressionLevel.nearest(defaults.integer(forKey: "CreateArchiveLevel")).rawValue,
                                 solid: defaults.bool(forKey: "CreateArchiveSolid"),
                                 recoveryRecord: defaults.bool(forKey: "CreateArchiveRecovery"))
        }
        set {
            defaults.set(newValue?.format.rawValue, forKey: "CreateArchiveFormat")
            defaults.set(newValue?.level, forKey: "CreateArchiveLevel")
            defaults.set(newValue?.solid, forKey: "CreateArchiveSolid")
            defaults.set(newValue?.recoveryRecord, forKey: "CreateArchiveRecovery")
        }
    }
    var revealAfterExtract: Bool {
        get { defaults.object(forKey: "RevealAfterExtract") == nil ? true : defaults.bool(forKey: "RevealAfterExtract") }
        set { defaults.set(newValue, forKey: "RevealAfterExtract") }
    }
    var revealAfterCompress: Bool {
        get { defaults.object(forKey: "RevealAfterCompress") == nil ? true : defaults.bool(forKey: "RevealAfterCompress") }
        set { defaults.set(newValue, forKey: "RevealAfterCompress") }
    }
    var checkUpdates: Bool {
        get { defaults.object(forKey: "CheckUpdates") == nil ? true : defaults.bool(forKey: "CheckUpdates") }
        set { defaults.set(newValue, forKey: "CheckUpdates") }
    }
}
