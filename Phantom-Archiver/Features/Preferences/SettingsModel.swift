import Foundation
import Observation

/// The RAR tool as Settings sees it: whether one is installed and which version, installing one, removing it. The
/// app's is RarTools; tests give one of their own, which touches no tool.
struct RarToolService {
    var isInstalled: () -> Bool
    var version: () -> String?
    var install: () -> Void
    var remove: () -> Void

    static let installed = RarToolService(isInstalled: { RarTools.available }, version: { RarTools.version },
                                          install: { _ = RarTools.ensureAvailable() }, remove: { RarTools.uninstall() })
}

/// What Settings shows and changes: the defaults Quick Compress and Create Archive start from, what happens after an
/// operation, the update check, the language, the RAR tool and the file associations. The settings go to the store it
/// is given and the language to the manager it is given: the app's own for the user, their own for tests and previews.
@MainActor
@Observable
final class SettingsModel: HostedModel {
    var defaultFormat: ArchiveFormat { didSet { save { $0.defaultFormat = defaultFormat } } }
    var defaultLevel: Int { didSet { save { $0.defaultLevel = defaultLevel } } }
    var solid: Bool { didSet { save { $0.solid = solid } } }
    var recoveryRecord: Bool { didSet { save { $0.recoveryRecord = recoveryRecord } } }
    var revealAfterExtract: Bool { didSet { save { $0.revealAfterExtract = revealAfterExtract } } }
    var revealAfterCompress: Bool { didSet { save { $0.revealAfterCompress = revealAfterCompress } } }
    var checkUpdates: Bool { didSet { save { $0.checkUpdates = checkUpdates } } }
    /// The version of the RAR tool installed; nil without one
    private(set) var rarVersion: String?
    private(set) var rarInstalled: Bool
    @ObservationIgnored private let store: PrefsStore
    @ObservationIgnored private let localization: LocalizationManager
    @ObservationIgnored private let tool: RarToolService
    @ObservationIgnored private let showAssociations: () -> Void
    /// While the settings are read again, nothing is saved: a format the store works out, RAR 5 when the tool is
    /// there and ZIP otherwise, stays worked out instead of being saved as chosen.
    @ObservationIgnored private var reloading = false

    init(store: PrefsStore = Prefs.store, localization: LocalizationManager = loc, tool: RarToolService = .installed,
         showAssociations: @escaping () -> Void = { Associations.show() }) {
        self.store = store
        self.localization = localization
        self.tool = tool
        self.showAssociations = showAssociations
        defaultFormat = store.defaultFormat
        defaultLevel = store.defaultLevel
        solid = store.solid
        recoveryRecord = store.recoveryRecord
        revealAfterExtract = store.revealAfterExtract
        revealAfterCompress = store.revealAfterCompress
        checkUpdates = store.checkUpdates
        rarVersion = tool.version()
        rarInstalled = tool.isInstalled()
    }

    /// The language chosen applies at once: the manager saves it and every window and menu follows.
    var language: LocalizationManager.Language {
        get { localization.current }
        set { localization.current = newValue }
    }

    /// Reads everything again, as the window does each time it is shown: the settings may have changed elsewhere, by
    /// Create Archive remembering its choices, and the RAR tool by its own question.
    func reload() {
        reloading = true
        defer { reloading = false }
        defaultFormat = store.defaultFormat
        defaultLevel = store.defaultLevel
        solid = store.solid
        recoveryRecord = store.recoveryRecord
        revealAfterExtract = store.revealAfterExtract
        revealAfterCompress = store.revealAfterCompress
        checkUpdates = store.checkUpdates
        refreshTool()
    }

    // MARK: Texts

    func title(of format: ArchiveFormat, _ loc: LocalizationManager) -> String {
        format.title(loc, rarAvailable: rarInstalled)
    }

    /// The line beside "RAR tool:": the version installed, or what the tool is needed for.
    func toolStatus(_ loc: LocalizationManager) -> String {
        rarVersion.map { loc.t("prefs_rar_installed", $0) } ?? loc.t("prefs_rar_not_installed")
    }

    /// The tool's button removes the one installed or installs one.
    func toolButtonTitle(_ loc: LocalizationManager) -> String {
        rarVersion == nil ? loc.t("prefs_rar_install") : loc.t("prefs_rar_remove")
    }

    // MARK: Actions

    func toolAction() {
        if rarInstalled { tool.remove() } else { tool.install() }
        refreshTool()
    }

    func associations() {
        showAssociations()
    }

    private func save(_ change: (PrefsStore) -> Void) {
        if !reloading { change(store) }
    }

    private func refreshTool() {
        rarVersion = tool.version()
        rarInstalled = tool.isInstalled()
    }
}
