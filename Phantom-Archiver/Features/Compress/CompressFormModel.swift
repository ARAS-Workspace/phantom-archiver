import Foundation
import Observation

/// What Create Archive asks for and the rules it keeps: which choices the format takes, the hint it shows, the file
/// that will be written, and what Create does with the choices. The choices it remembers go to the store it is given:
/// the app's own for the user, a suite of their own for tests and previews.
@MainActor
@Observable
final class CompressFormModel {
    /// What Create comes to: nothing without a path, nothing while the RAR tool is missing, a question while the
    /// passwords differ, or the options to compress with.
    enum Outcome: Equatable {
        case noPath
        case noRarTool
        case passwordsDiffer
        case create(CompressOptions)
    }

    let itemCount: Int
    /// The file that will be written; following the format and the SFX choice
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
    @ObservationIgnored private let options: CompressOptions
    @ObservationIgnored private let store: PrefsStore
    @ObservationIgnored private let rarAvailable: () -> Bool

    init(options: CompressOptions, itemCount: Int, store: PrefsStore = Prefs.store,
         rarAvailable: @escaping () -> Bool = { RarTools.available }) {
        self.options = options
        self.itemCount = itemCount
        self.store = store
        self.rarAvailable = rarAvailable
        path = CompressOptions.archivePath(options.archivePath, format: options.format, sfx: options.sfx)
        format = options.format
        level = options.level
        encryptNames = options.encryptNames
        solid = options.solid
        recoveryRecord = options.recoveryRecord
        sfx = options.sfx
        deleteAfter = options.deleteAfter
    }

    // MARK: Rules

    var takesLevel: Bool { format.supportsLevel }
    var takesPassword: Bool { format.supportsPassword }
    /// Names are encrypted with the password, so the choice waits for one
    var takesEncryptNames: Bool { format.supportsEncryptNames && !password.isEmpty }
    var takesSolid: Bool { format.supportsSolid }
    var takesRecoveryRecord: Bool { format.supportsRecovery }
    var takesSfx: Bool { format.supportsSFX }
    var takesVolumes: Bool { format.supportsVolumes }
    private var sfxChosen: Bool { takesSfx && sfx }

    /// The line under the format.
    func hint(_ loc: LocalizationManager) -> String {
        switch format {
        case .rar5: return rarAvailable() ? loc.t("format_hint_rar5") : loc.t("format_hint_rar_tool_required")
        case .sevenZip: return loc.t("format_hint_7z")
        case .zip: return loc.t("format_hint_zip")
        case .tar: return loc.t("format_hint_tar")
        case .tgz, .txz, .tbz2: return loc.t("format_hint_tar_compressed")
        }
    }

    /// The path field shows the file that will be written, following the format and the SFX choice.
    private func followFormat() {
        let trimmed = path.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return }
        path = CompressOptions.archivePath(trimmed, format: format, sfx: sfxChosen)
    }

    // MARK: Create

    /// The options chosen, the choices to remember saved in the store; or what keeps them from being taken.
    /// `ensureRarTool` asks for the RAR tool when the format needs it and it is missing.
    func create(ensureRarTool: () -> Bool = RarTools.ensureAvailable) -> Outcome {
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
        remember(chosen)
        return .create(chosen)
    }

    /// The last choices, which the next Create Archive starts from.
    private func remember(_ chosen: CompressOptions) {
        store.defaultFormat = chosen.format
        store.defaultLevel = chosen.level
        store.solid = chosen.solid
        store.recoveryRecord = chosen.recoveryRecord
    }
}
