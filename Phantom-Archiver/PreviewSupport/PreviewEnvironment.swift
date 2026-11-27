#if DEBUG
import SwiftUI

extension View {
    func previewEnvironment(_ loc: LocalizationManager) -> some View {
        environment(loc)
    }
}

extension LocalizationManager {
    static func preview(_ language: Language, defaults: UserDefaults = PreviewEnvironment.defaults) -> LocalizationManager {
        preview(code: language.code, defaults: defaults)
    }

    static func preview(code: String, defaults: UserDefaults = PreviewEnvironment.defaults) -> LocalizationManager {
        LocalizationManager(defaults: defaults, environment: [DebugVariable.language.name: code])
    }
}

enum PreviewEnvironment {
    static var defaults: UserDefaults { UserDefaults(suiteName: "com.arasworkspace.Phantom-Archiver.previews") ?? Prefs.defaults }
}
#endif
