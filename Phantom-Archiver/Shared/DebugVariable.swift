import Foundation

/// The environment variables the app reads besides the user's own settings: the answers the tests give its questions
/// (DebugPrompter), the place and version a copy stands in for, the unseen windows, the language pinned, the update
/// check held back and the windows saved as pictures. The scheme's actions and the copies the tests start set them; a
/// user's run sets none. Each name is written here alone.
enum DebugVariable: String, CaseIterable {
    case confirm = "PHANTOM_ARCHIVER_DEBUG_CONFIRM"
    case password = "PHANTOM_ARCHIVER_DEBUG_PASSWORD"
    case passwordRetry = "PHANTOM_ARCHIVER_DEBUG_PASSWORD_RETRY"
    case overwrite = "PHANTOM_ARCHIVER_DEBUG_OVERWRITE"
    case update = "PHANTOM_ARCHIVER_DEBUG_UPDATE"
    case choose = "PHANTOM_ARCHIVER_DEBUG_CHOOSE"
    case rarTool = "PHANTOM_ARCHIVER_DEBUG_RARTOOL"
    case format = "PHANTOM_ARCHIVER_DEBUG_FORMAT"
    case encryptNames = "PHANTOM_ARCHIVER_DEBUG_ENCNAMES"
    case placement = "PHANTOM_ARCHIVER_DEBUG_PLACEMENT"
    case version = "PHANTOM_ARCHIVER_DEBUG_VERSION"
    case unseen = "PHANTOM_ARCHIVER_DEBUG_UNSEEN"
    case language = "PHANTOM_ARCHIVER_LANG"
    case noUpdateCheck = "PHANTOM_ARCHIVER_NO_UPDATE_CHECK"
    case snapshot = "PHANTOM_ARCHIVER_SNAPSHOT"
    case snapshotDelay = "PHANTOM_ARCHIVER_SNAPSHOT_DELAY"

    /// The value in `environment`, the process's unless one is given; nil when the variable is not set.
    func value(in environment: [String: String] = ProcessInfo.processInfo.environment) -> String? {
        environment[rawValue]
    }
}
