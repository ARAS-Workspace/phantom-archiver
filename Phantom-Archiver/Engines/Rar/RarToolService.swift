import Foundation

/// @witness SettingsModelTests.testTheRarToolsRow
/// @witness SettingsWindowTests.testTheRarToolsButton
/// @witness CompressFormModelTests.testCreateAsksForTheRarToolOnlyForRar
/// @witness PrefsStoreTests
struct RarToolService {
    var available: () -> Bool
    var state: () -> RarTools.Tool
    var ensure: () -> Bool
    var remove: () -> Void

    static let installed = RarToolService(available: { RarTools.available }, state: { RarTools.tool },
                                          ensure: { RarTools.ensureAvailable() }, remove: { RarTools.uninstall() })
}
