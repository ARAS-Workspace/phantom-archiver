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
    static let entries: [PreviewEntry] = about + progress + dock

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

    /// The icon of the archive's type, as for an archive still to be made: nothing is read from the disk.
    private static func progressView(_ model: OperationProgress, showsDetails: Bool = false) -> some View {
        OperationProgressView(model: model, icon: ProgressWindow.icon(ofType: (model.archive as NSString).pathExtension),
                              showsDetails: showsDetails)
    }
}
#endif
