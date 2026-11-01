import Foundation

/// @witness DebugVariableTests.testTheSchemeSetsOnlyTheAppsVariables
/// @witness DebugAnswersTests
enum DebugVariable: CaseIterable {
    case confirm
    case password
    case passwordRetry
    case overwrite
    case update
    case choose
    case rarTool
    case format
    case encryptNames
    case placement
    case version
    case unseen
    case language
    case noUpdateCheck
    case snapshot
    case snapshotDelay
    case sweep
    case compress

    func value(in environment: [String: String] = ProcessInfo.processInfo.environment) -> String? {
        #if DEBUG
        environment[name]
        #else
        nil
        #endif
    }

    var name: String {
        switch self {
        case .confirm: "PHANTOM_ARCHIVER_DEBUG_CONFIRM"
        case .password: "PHANTOM_ARCHIVER_DEBUG_PASSWORD"
        case .passwordRetry: "PHANTOM_ARCHIVER_DEBUG_PASSWORD_RETRY"
        case .overwrite: "PHANTOM_ARCHIVER_DEBUG_OVERWRITE"
        case .update: "PHANTOM_ARCHIVER_DEBUG_UPDATE"
        case .choose: "PHANTOM_ARCHIVER_DEBUG_CHOOSE"
        case .rarTool: "PHANTOM_ARCHIVER_DEBUG_RARTOOL"
        case .format: "PHANTOM_ARCHIVER_DEBUG_FORMAT"
        case .encryptNames: "PHANTOM_ARCHIVER_DEBUG_ENCNAMES"
        case .placement: "PHANTOM_ARCHIVER_DEBUG_PLACEMENT"
        case .version: "PHANTOM_ARCHIVER_DEBUG_VERSION"
        case .unseen: "PHANTOM_ARCHIVER_DEBUG_UNSEEN"
        case .language: "PHANTOM_ARCHIVER_LANG"
        case .noUpdateCheck: "PHANTOM_ARCHIVER_NO_UPDATE_CHECK"
        case .snapshot: "PHANTOM_ARCHIVER_SNAPSHOT"
        case .snapshotDelay: "PHANTOM_ARCHIVER_SNAPSHOT_DELAY"
        case .sweep: "PHANTOM_ARCHIVER_DEBUG_SWEEP"
        case .compress: "PHANTOM_ARCHIVER_DEBUG_COMPRESS"
        }
    }
}
