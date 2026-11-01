import AppKit
import Observation

/// @witness CompressFormModelTests
@MainActor
@Observable
final class CompressFormModel: ModalModel {
    enum Submission: Equatable {
        case noPath
        case noRarTool
        case passwordsDiffer
        case refused(String)
        case create(CompressOptions)
    }

    let itemCount: Int
    var path: String
    var format: ArchiveFormat { didSet { followFormat() } }
    var level: Int
    var password = ""
    var passwordRepeat = ""
    var encryptNames: Bool
    var solid: Bool
    var recoveryRecord: Bool
    var sfx: Bool { didSet { followFormat() } }
    var deleteAfter: Bool
    var volumeSize = ""
    @ObservationIgnored var finish: (CompressOptions?) -> Void = { _ in }
    @ObservationIgnored var beep: () -> Void = { NSSound.beep() }
    @ObservationIgnored var ensureRarTool: () -> Bool = { RarTools.ensureAvailable() }
    @ObservationIgnored private let options: CompressOptions
    @ObservationIgnored private let store: PrefsStore
    @ObservationIgnored private let rarAvailable: () -> Bool

    init(options: CompressOptions, itemCount: Int, store: PrefsStore = Prefs.store,
         rarAvailable: @escaping () -> Bool = { RarTools.available }) {
        self.options = options
        self.itemCount = itemCount
        self.store = store
        self.rarAvailable = rarAvailable
        let last = store.createChoices
        let format = last?.format ?? options.format
        path = CompressOptions.archivePath(options.archivePath, format: format, sfx: options.sfx)
        self.format = format
        level = last?.level ?? options.level
        encryptNames = options.encryptNames
        solid = last?.solid ?? options.solid
        recoveryRecord = last?.recoveryRecord ?? options.recoveryRecord
        sfx = options.sfx
        deleteAfter = options.deleteAfter
    }

    // MARK: Rules

    var takesLevel: Bool { format.supportsLevel }
    var takesPassword: Bool { format.supportsPassword }
    var takesEncryptNames: Bool { format.supportsEncryptNames && !password.isEmpty }
    var takesSolid: Bool { format.supportsSolid }
    var takesRecoveryRecord: Bool { format.supportsRecovery }
    var takesSfx: Bool { format.supportsSFX }
    var takesVolumes: Bool { format.supportsVolumes }
    private var sfxChosen: Bool { takesSfx && sfx }

    func title(of format: ArchiveFormat, _ loc: LocalizationManager) -> String {
        format.title(loc, rarAvailable: rarAvailable())
    }

    /// @witness CompressFormModelTests.testTheHintNamesTheFormatAndAMissingRarTool
    func hint(_ loc: LocalizationManager) -> String {
        switch format {
        case .rar5: return rarAvailable() ? loc.t("format_hint_rar5") : loc.t("format_hint_rar_tool_required")
        case .sevenZip: return loc.t("format_hint_7z")
        case .zip: return loc.t("format_hint_zip")
        case .tar: return loc.t("format_hint_tar")
        case .tgz, .txz, .tbz2: return loc.t("format_hint_tar_compressed")
        }
    }

    /// @witness CompressFormModelTests.testThePathFollowsTheFormatAndTheSfxChoice
    private func followFormat() {
        let trimmed = path.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return }
        path = CompressOptions.archivePath(trimmed, format: format, sfx: sfxChosen)
    }

    // MARK: The window's actions

    /// @witness CompressWindowTests.testReturnCreatesWithTheChoicesMade
    /// @witness CompressWindowTests.testWithoutAPathCreateBeepsAndStays
    /// @witness CompressWindowTests.testPasswordsThatDifferAreQuestioned
    /// @witness CompressWindowTests.testAChoiceTheFormatCannotTakeIsToldWithTheWindowUp
    func submit() {
        switch create(ensureRarTool: ensureRarTool) {
        case .noPath: beep()
        case .noRarTool: break
        case .passwordsDiffer:
            Dialogs.error(loc.t("compress_password_mismatch_title"), loc.t("compress_password_mismatch_message"))
        case .refused(let problem): Dialogs.error(loc.t("compress_settings_title"), problem)
        case .create(let chosen): finish(chosen)
        }
    }

    func cancel() {
        finish(nil)
    }

    /// @witness CompressWindowTests.testBrowseAsksForASavePanel
    /// @witness CompressWindowTests.testBrowseTakesThePathChosen
    /// @witness CompressWindowTests.testBrowseFollowsTheNameChosen
    func browse() {
        var panel = Panel(kind: .save)
        panel.title = loc.t("compress_save_panel_title")
        panel.name = (path as NSString).lastPathComponent
        panel.directory = URL(fileURLWithPath: (path as NSString).deletingLastPathComponent)
        guard let url = Dialogs.choose(panel).first else { return }
        if let named = ArchiveFormat.detect(fromPath: url.path) { format = named }
        path = uniquePath(CompressOptions.archivePath(url.path, format: format, sfx: sfxChosen), taken: Ops.isTaken)
    }

    // MARK: Create

    /// @witness CompressFormModelTests.testCreateWantsAPath
    /// @witness CompressFormModelTests.testCreateAsksForTheRarToolOnlyForRar
    /// @witness CompressFormModelTests.testCreateWantsThePasswordsToMatch
    /// @witness CompressFormModelTests.testCreateKeepsWhatTheFormatTakes
    /// @witness CompressFormModelTests.testCreateRefusesWhatTheFormatCannotTake
    func create(ensureRarTool: () -> Bool = RarTools.ensureAvailable) -> Submission {
        let trimmed = path.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return .noPath }
        if format.isRar, !ensureRarTool() { return .noRarTool }
        if takesPassword, password != passwordRepeat { return .passwordsDiffer }
        var chosen = options
        chosen.archivePath = CompressOptions.archivePath(trimmed, format: format, sfx: sfxChosen)
        chosen.format = format
        chosen.level = level
        chosen.password = (takesPassword && !password.isEmpty) ? password : nil
        chosen.encryptNames = format.supportsEncryptNames && encryptNames
        chosen.solid = takesSolid && solid
        chosen.recoveryRecord = takesRecoveryRecord && recoveryRecord
        chosen.sfx = sfxChosen
        chosen.deleteAfter = deleteAfter
        let volume = volumeSize.trimmingCharacters(in: .whitespaces)
        chosen.volumeSize = (takesVolumes && !volume.isEmpty) ? volume : nil
        if let problem = Ops.passwordProblem(chosen.password, format: format) { return .refused(problem) }
        if !format.isRar, chosen.volumeBytes == nil { return .refused(loc.t("compress_invalid_volume_size", volume)) }
        remember(chosen)
        return .create(chosen)
    }

    /// @witness CompressFormModelTests.testCreateRemembersTheChoicesInItsStore
    private func remember(_ chosen: CompressOptions) {
        store.createChoices = PrefsStore.CreateChoices(format: chosen.format, level: chosen.level, solid: chosen.solid,
                                                       recoveryRecord: chosen.recoveryRecord)
    }
}
