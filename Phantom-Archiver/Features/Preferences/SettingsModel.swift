import Foundation
import Observation

/// @witness SettingsModelTests.testTheRarToolsRow
/// @witness SettingsWindowTests.testTheRarToolsButton
struct RarToolService {
    var state: () -> RarTools.Tool
    var install: () -> Void
    var remove: () -> Void

    static let installed = RarToolService(state: { RarTools.tool }, install: { _ = RarTools.ensureAvailable() },
                                          remove: { RarTools.uninstall() })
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
    private(set) var rarTool: RarTools.Tool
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
        rarTool = tool.state()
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
        format.title(loc, rarAvailable: rarTool != .missing)
    }

    /// @witness SettingsModelTests.testTheRarToolsRow
    /// @witness SettingsModelTests.testASystemToolIsNamedAndLeftWhereItIs
    func toolStatus(_ loc: LocalizationManager) -> String {
        switch rarTool {
        case .missing: return loc.t("prefs_rar_not_installed")
        case .own(let version): return loc.t("prefs_rar_installed", version)
        case let .system(version, path): return loc.t("prefs_rar_system", version, path)
        }
    }

    func toolButtonTitle(_ loc: LocalizationManager) -> String {
        rarTool == .missing ? loc.t("prefs_rar_install") : loc.t("prefs_rar_remove")
    }

    /// @witness SettingsWindowTests.testASystemToolHasNoButton
    var showsToolButton: Bool {
        if case .system = rarTool { return false }
        return true
    }

    // MARK: Actions

    func toolAction() {
        switch rarTool {
        case .missing: tool.install()
        case .own: tool.remove()
        case .system: break
        }
        refreshTool()
    }

    func associations() {
        showAssociations()
    }

    private func save(_ change: (PrefsStore) -> Void) {
        if !reloading { change(store) }
    }

    private func refreshTool() {
        rarTool = tool.state()
    }
}
