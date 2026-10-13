#if DEBUG
import SwiftUI

extension View {
    /// What every preview and catalog image runs in: a language manager of its own, so neither the canvas nor a test
    /// touches the language the user chose.
    func previewEnvironment(_ loc: LocalizationManager) -> some View {
        environment(loc)
    }
}

extension LocalizationManager {
    /// A manager of its own in `language`. A choice made on it is saved in `defaults`, never in the user's.
    static func preview(_ language: Language, defaults: UserDefaults = PreviewEnvironment.defaults) -> LocalizationManager {
        LocalizationManager(defaults: defaults, environment: [DebugVariable.language.rawValue: language.rawValue])
    }
}

enum PreviewEnvironment {
    /// Where a preview's language manager would save a choice; the previews themselves never make one. Computed, as a
    /// stored UserDefaults is not Sendable.
    static var defaults: UserDefaults { UserDefaults(suiteName: "com.arasworkspace.Phantom-Archiver.previews") ?? .standard }
}
#endif
