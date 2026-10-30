import Foundation
import Observation

/// @witness SettingsModelTests.testTheRarToolsRow
/// @witness SettingsWindowTests.testTheRarToolsButton
struct RarToolService {
    var isInstalled: () -> Bool
    var version: () -> String?
    var install: () -> Void
    var remove: () -> Void

    static let installed = RarToolService(isInstalled: { RarTools.available }, version: { RarTools.version },
                                          install: { _ = RarTools.ensureAvailable() }, remove: { RarTools.uninstall() })
}

/// @witness SettingsModelTests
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
    private(set) var rarVersion: String?
    private(set) var rarInstalled: Bool
    @ObservationIgnored private let store: PrefsStore
    @ObservationIgnored private let tool: RarToolService
    @ObservationIgnored private let showAssociations: () -> Void
    @ObservationIgnored private var reloading = false

    init(store: PrefsStore = Prefs.store, tool: RarToolService = .installed,
         showAssociations: @escaping () -> Void = { Associations.show() }) {
        self.store = store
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

    /// @witness SettingsModelTests.testReloadReadsWithoutSaving
    /// @witness SettingsWindowTests.testShownAgainTheOneWindowReadsTheSettingsAgain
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

    /// @witness SettingsModelTests.testTheRarToolsRow
    func toolStatus(_ loc: LocalizationManager) -> String {
        rarVersion.map { loc.t("prefs_rar_installed", $0) } ?? loc.t("prefs_rar_not_installed")
    }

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
