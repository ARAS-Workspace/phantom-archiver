#if DEBUG
import SwiftUI

/// The three ways a #Preview shows a catalog entry; its title ends in " — Light", " — Dark" or " — Turkish".
enum PreviewVariant: CaseIterable {
    case light, dark, turkish

    var language: LocalizationManager.Language { self == .turkish ? .tr : .en }
    var scheme: ColorScheme { self == .dark ? .dark : .light }
}

/// One named, deterministic state of a view: what its #Previews show and what PreviewCatalogTests draws.
struct PreviewEntry: Identifiable {
    /// The state's name, as its #Preview titles carry it before " — ".
    let id: String
    /// The size the view is drawn at; nil for the size it asks for.
    let size: CGSize?
    /// Whether the state shows no text, so English and Turkish draw alike.
    let wordless: Bool
    /// The view, with fresh models on every call; the language comes from the environment.
    let make: @MainActor () -> AnyView

    init<Content: View>(_ id: String, size: CGSize? = nil, wordless: Bool = false,
                        @ViewBuilder _ make: @escaping @MainActor () -> Content) {
        self.id = id
        self.size = size
        self.wordless = wordless
        self.make = { AnyView(make()) }
    }
}

/// Every state the previews show, in one list the tests walk.
@MainActor
enum PreviewCatalog {
    static let entries: [PreviewEntry] = about + progress + dock + createArchive + settings + prompts + archiveWindow

    /// The entry in `loc`'s language, at the entry's size.
    static func view(_ entry: PreviewEntry, loc: LocalizationManager) -> some View {
        entry.make()
            .previewEnvironment(loc)
            .frame(width: entry.size?.width, height: entry.size?.height)
    }

    /// What a #Preview shows: the entry with a language manager of its own, in the variant's scheme. The canvas
    /// follows .preferredColorScheme; an image drawn without a window takes the scheme from its hosting view.
    static func preview(_ id: String, _ variant: PreviewVariant) -> some View {
        guard let entry = entries.first(where: { $0.id == id }) else { preconditionFailure("No preview entry \(id)") }
        return view(entry, loc: .preview(variant.language))
            .preferredColorScheme(variant.scheme)
    }
}

extension PreviewCatalog {
    static let about: [PreviewEntry] = [
        PreviewEntry("About") { AboutView(model: PreviewFixtures.aboutModel()) },
        PreviewEntry("Licences", size: CGSize(width: 640, height: 520)) { LicencesView(model: PreviewFixtures.licencesModel()) },
    ]

    static let progress: [PreviewEntry] = [
        PreviewEntry("Progress 7-Zip") { progressView(PreviewFixtures.extracting()) },
        PreviewEntry("Progress rar") { progressView(PreviewFixtures.compressingWithRar()) },
        PreviewEntry("Progress preparing") { progressView(PreviewFixtures.preparing()) },
        PreviewEntry("Progress cancelling") { progressView(PreviewFixtures.cancelling()) },
        PreviewEntry("Progress details") { progressView(PreviewFixtures.extracting(), showsDetails: true) },
    ]

    static let dock: [PreviewEntry] = [
        PreviewEntry("Dock tile", size: CGSize(width: 128, height: 128), wordless: true) { DockTileView(fraction: 0.42) },
        PreviewEntry("Dock tile preparing", size: CGSize(width: 128, height: 128), wordless: true) { DockTileView(fraction: nil) },
    ]

    static let createArchive: [PreviewEntry] = [
        PreviewEntry("Create Archive ZIP") {
            CompressFormView(model: PreviewFixtures.form("/Users/me/Desktop/Fotoğraflar 2025.zip", .zip))
        },
        PreviewEntry("Create Archive RAR") {
            CompressFormView(model: PreviewFixtures.form("/Users/me/Desktop/Projeler.rar", .rar5) {
                $0.solid = true
                $0.recoveryRecord = true
            })
        },
        PreviewEntry("Create Archive RAR without the tool") {
            CompressFormView(model: PreviewFixtures.form("/Users/me/Desktop/Projeler.rar", .rar5, rar: false))
        },
        PreviewEntry("Create Archive 7z with a password") {
            CompressFormView(model: PreviewFixtures.form("/Users/me/Desktop/Yedek.7z", .sevenZip) {
                $0.password = "secret"
                $0.passwordRepeat = "secret"
                $0.encryptNames = true
                $0.volumeSize = "700M"
            })
        },
        PreviewEntry("Create Archive TAR.GZ") {
            CompressFormView(model: PreviewFixtures.form("/Users/me/Desktop/kaynak.tar.gz", .tgz))
        },
        PreviewEntry("Create Archive long path") {
            CompressFormView(model: PreviewFixtures.form(
                "/Users/me/Belgeler/Proje Arşivi/2026 Bütçe ve Sözleşmeler/Çeyrek Raporları — Ekim ve Kasım.zip", .zip))
        },
        PreviewEntry("Create Archive many items") {
            CompressFormView(model: PreviewFixtures.form("/Users/me/Desktop/Arşiv.zip", .zip, items: 1234))
        },
    ]

    static let settings: [PreviewEntry] = [
        PreviewEntry("Settings") { SettingsView(model: PreviewFixtures.settings(rarVersion: "7.23")) },
        PreviewEntry("Settings without the RAR tool") { SettingsView(model: PreviewFixtures.settings(rarVersion: nil)) },
    ]

    static let prompts: [PreviewEntry] = [
        PreviewEntry("Question delete") { PromptView(model: PreviewPrompts.delete()) },
        PreviewEntry("Question associations") { PromptView(model: PreviewPrompts.associations()) },
        PreviewEntry("Question not again") { PromptView(model: PreviewPrompts.notAgain()) },
        PreviewEntry("Question update") { PromptView(model: PreviewPrompts.update()) },
        PreviewEntry("Error with details") { PromptView(model: PreviewPrompts.error()) },
        PreviewEntry("Information") { PromptView(model: PreviewPrompts.information()) },
        PreviewEntry("Password") { PromptView(model: PreviewPrompts.password()) },
        PreviewEntry("Overwrite") { PromptView(model: PreviewPrompts.overwrite()) },
    ]

    /// The window's content at the size of a new window under its toolbar.
    static let archiveWindow: [PreviewEntry] = [
        PreviewEntry("Archive window empty", size: CGSize(width: 900, height: 520)) { ArchiveWindowView(archive: PreviewArchives.empty()) },
        PreviewEntry("Archive window", size: CGSize(width: 900, height: 520)) { ArchiveWindowView(archive: PreviewArchives.window()) },
        PreviewEntry("Archive window no matches", size: CGSize(width: 900, height: 520)) {
            ArchiveWindowView(archive: PreviewArchives.window(selecting: nil, filter: "xyz"))
        },
        PreviewEntry("Archive window info panel", size: CGSize(width: 900, height: 520)) {
            ArchiveWindowView(archive: PreviewArchives.window(showingInfo: true))
        },
    ]

    /// The icon of the archive's type, as for an archive still to be made: nothing is read from the disk.
    private static func progressView(_ model: OperationProgress, showsDetails: Bool = false) -> some View {
        OperationProgressView(model: model, icon: ProgressWindow.icon(ofType: (model.archive as NSString).pathExtension),
                              showsDetails: showsDetails)
    }
}
#endif
