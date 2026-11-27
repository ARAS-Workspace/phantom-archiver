import Foundation
import Observation

let loc = LocalizationManager.shared

/// @witness LocalizationManagerTests
/// @witness LocalizationTests
@Observable
final class LocalizationManager: @unchecked Sendable {

    enum Language: String, CaseIterable, Identifiable, Sendable {
        case tr, en
        var id: String { rawValue }

        var flag: String {
            switch self {
            case .tr: return "\u{1F1F9}\u{1F1F7}"
            case .en: return "\u{1F1FA}\u{1F1F8}"
            }
        }

        var displayName: String {
            switch self {
            case .tr: return "Türkçe"
            case .en: return "English"
            }
        }

        /// @witness LocalizationManagerTests.testEachLanguageNamesTheOther
        var other: Language {
            switch self {
            case .tr: return .en
            case .en: return .tr
            }
        }

        init(identifier: String) {
            self = identifier.lowercased().hasPrefix("tr") ? .tr : .en
        }
    }

    static let shared = LocalizationManager()
    static let didChange = Notification.Name("LocalizationManagerDidChange")
    static let defaultsKey = "Language"

    private let defaults: UserDefaults
    private let lock = NSLock()
    @ObservationIgnored private var language: Language
    @ObservationIgnored private var strings: [String: String]

    var current: Language {
        get {
            access(keyPath: \.current)
            return lock.withLock { language }
        }
        set {
            dispatchPrecondition(condition: .onQueue(.main))
            guard newValue != lock.withLock({ language }) else { return }
            let loaded = Self.loadStrings(for: newValue)
            withMutation(keyPath: \.current) {
                lock.withLock {
                    language = newValue
                    strings = loaded
                }
            }
            defaults.set(newValue.rawValue, forKey: Self.defaultsKey)
            NotificationCenter.default.post(name: Self.didChange, object: self)
        }
    }

    init(defaults: UserDefaults = Prefs.defaults, environment: [String: String] = ProcessInfo.processInfo.environment) {
        self.defaults = defaults
        language = Self.resolveLanguage(defaults: defaults, environment: environment)
        strings = Self.loadStrings(for: language)
    }

    func t(_ key: String) -> String {
        access(keyPath: \.current)
        return lock.withLock { strings[key] } ?? key
    }

    func t(_ key: String, _ args: CVarArg...) -> String {
        String(format: t(key), arguments: args)
    }

    /// @witness LocalizationManagerTests.testTheSavedChoiceWins
    /// @witness LocalizationManagerTests.testPhantomArchiverLangOverridesTheSavedChoice
    private static func resolveLanguage(defaults: UserDefaults, environment: [String: String]) -> Language {
        if let forced = DebugVariable.language.value(in: environment) {
            return Language(identifier: forced)
        }
        if let saved = defaults.string(forKey: defaultsKey), !saved.isEmpty {
            return Language(identifier: saved)
        }
        if let preferred = Bundle.main.preferredLocalizations.first {
            return Language(identifier: preferred)
        }
        return .en
    }

    static func loadStrings(for language: Language) -> [String: String] {
        guard let url = Bundle.main.url(forResource: language.rawValue, withExtension: "json", subdirectory: "translations"),
              let data = try? Data(contentsOf: url),
              let pack = try? JSONDecoder().decode(Pack.self, from: data)
        else { return [:] }
        return pack.data
    }
}

// MARK: - Language packs

extension LocalizationManager {
    struct Metadata: Decodable, Equatable, Sendable {
        let code: String
        let name: String
        let readme: String?
    }

    struct Pack: Decodable, Sendable {
        let metadata: Metadata
        let data: [String: String]
    }
}
