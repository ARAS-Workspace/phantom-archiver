import Foundation
import Observation

let loc = LocalizationManager.shared

/// @witness LocalizationManagerTests
/// @witness LocalizationTests
@Observable
final class LocalizationManager: @unchecked Sendable {
    struct Language: Decodable, Hashable, Identifiable, Sendable {
        let code: String
        let name: String
        let readme: String?
        var id: String { code }
    }

    struct Pack: Decodable, Sendable {
        let metadata: Language
        let data: [String: String]
    }

    static let shared = LocalizationManager()
    static let didChange = Notification.Name("LocalizationManagerDidChange")
    static let defaultsKey = "Language"
    static let english = "en"
    static let bundledPacks = Bundle.main.url(forResource: "translations", withExtension: nil) ?? Bundle.main.bundleURL

    /// @witness LocalizationManagerTests.testAPackAddedToTheFolderIsALanguage
    /// @witness SettingsWindowTests.testAPackAddedToTheAppIsListedAndChosen
    let languages: [Language]
    private let packs: [String: Pack]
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
            guard newValue.code != lock.withLock({ language.code }) else { return }
            let loaded = texts(of: newValue)
            withMutation(keyPath: \.current) {
                lock.withLock {
                    language = newValue
                    strings = loaded
                }
            }
            defaults.set(newValue.code, forKey: Self.defaultsKey)
            NotificationCenter.default.post(name: Self.didChange, object: self)
        }
    }

    init(defaults: UserDefaults = Prefs.defaults, environment: [String: String] = ProcessInfo.processInfo.environment,
         packs folder: URL = LocalizationManager.bundledPacks, preferredLanguages: [String] = Locale.preferredLanguages) {
        let found = Self.packs(in: folder)
        let packs = Dictionary(found.map { ($0.metadata.code, $0) }) { first, _ in first }
        let language = Self.resolveLanguage(packs, defaults: defaults, environment: environment, preferredLanguages: preferredLanguages)
        self.packs = packs
        languages = found.map(\.metadata)
        self.defaults = defaults
        self.language = language
        strings = Self.texts(of: language.code, in: packs)
    }

    func t(_ key: String) -> String {
        access(keyPath: \.current)
        return lock.withLock { strings[key] } ?? key
    }

    func t(_ key: String, _ args: CVarArg...) -> String {
        String(format: t(key), arguments: args)
    }

    /// @witness LocalizationManagerTests.testAPackAddedToTheFolderIsALanguage
    func texts(of language: Language) -> [String: String] {
        Self.texts(of: language.code, in: packs)
    }

    private static func texts(of code: String, in packs: [String: Pack]) -> [String: String] {
        (packs[english]?.data ?? [:]).merging(packs[code]?.data ?? [:]) { $1 }
    }

    /// @witness LocalizationManagerTests.testTheSavedChoiceWins
    /// @witness LocalizationManagerTests.testPhantomArchiverLangOverridesTheSavedChoice
    /// @witness LocalizationManagerTests.testASavedLanguageWithoutItsPackIsNoChoice
    /// @witness LocalizationManagerTests.testWithoutASavedChoiceTheSystemsLanguageIsTaken
    private static func resolveLanguage(_ packs: [String: Pack], defaults: UserDefaults, environment: [String: String],
                                        preferredLanguages: [String]) -> Language {
        for code in [DebugVariable.language.value(in: environment), defaults.string(forKey: defaultsKey)].compactMap({ $0 }) {
            if let pack = packs[code] { return pack.metadata }
        }
        let system = Bundle.preferredLocalizations(from: Array(packs.keys), forPreferences: preferredLanguages + [english]).first
        return system.flatMap { packs[$0] }?.metadata ?? Language(code: english, name: "English", readme: nil)
    }

    /// @witness LocalizationManagerTests.testOnlyPacksNamedForTheirLanguageAreLanguages
    private static func packs(in folder: URL) -> [Pack] {
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        return files.filter { $0.pathExtension == "json" }
            .compactMap { file -> Pack? in
                guard let data = try? Data(contentsOf: file), let pack = try? JSONDecoder().decode(Pack.self, from: data),
                      pack.metadata.code == file.deletingPathExtension().lastPathComponent
                else { return nil }
                return pack
            }
            .sorted { $0.metadata.name.localizedStandardCompare($1.metadata.name) == .orderedAscending }
    }
}
