#if DEBUG
import SwiftUI

enum PreviewVariant: CaseIterable {
    case light, dark, turkish

    var language: LocalizationManager.Language { self == .turkish ? .tr : .en }
    var scheme: ColorScheme { self == .dark ? .dark : .light }
}

/// @witness PreviewCatalogTests.testEntryNamesAreUnique
struct PreviewEntry: Identifiable {
    let id: String
    let size: CGSize?
    let wordless: Bool
    let make: @MainActor () -> AnyView

    init<Content: View>(_ id: String, size: CGSize? = nil, wordless: Bool = false,
                        @ViewBuilder _ make: @escaping @MainActor () -> Content) {
        self.id = id
        self.size = size
        self.wordless = wordless
        self.make = { AnyView(make()) }
    }
}

/// @witness PreviewCatalogTests
@MainActor
enum PreviewCatalog {
    static let entries: [PreviewEntry] = about + progress + dock + createArchive + settings + prompts + archiveWindow

    static func view(_ entry: PreviewEntry, loc: LocalizationManager) -> some View {
        entry.make()
            .previewEnvironment(loc)
            .frame(width: entry.size?.width, height: entry.size?.height)
    }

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
            compressForm(PreviewFixtures.form("/Users/me/Desktop/Fotoğraflar 2025.zip", .zip))
        },
        PreviewEntry("Create Archive RAR") {
            compressForm(PreviewFixtures.form("/Users/me/Desktop/Projeler.rar", .rar5) {
                $0.solid = true
                $0.recoveryRecord = true
            })
        },
        PreviewEntry("Create Archive RAR without the tool") {
            compressForm(PreviewFixtures.form("/Users/me/Desktop/Projeler.rar", .rar5, rar: false))
        },
        PreviewEntry("Create Archive 7z with a password") {
            compressForm(PreviewFixtures.form("/Users/me/Desktop/Yedek.7z", .sevenZip) {
                $0.password = "secret"
                $0.passwordRepeat = "secret"
                $0.encryptNames = true
                $0.volumeSize = "700M"
            })
        },
        PreviewEntry("Create Archive TAR.GZ") {
            compressForm(PreviewFixtures.form("/Users/me/Desktop/kaynak.tar.gz", .tgz))
        },
        PreviewEntry("Create Archive long path") {
            compressForm(PreviewFixtures.form(
                "/Users/me/Belgeler/Proje Arşivi/2026 Bütçe ve Sözleşmeler/Çeyrek Raporları — Ekim ve Kasım.zip", .zip))
        },
        PreviewEntry("Create Archive many items") {
            compressForm(PreviewFixtures.form("/Users/me/Desktop/Arşiv.zip", .zip, items: 1234))
        },
    ]

    static let settings: [PreviewEntry] = [
        PreviewEntry("Settings") { settings(PreviewFixtures.settings(rarVersion: "7.23")) },
        PreviewEntry("Settings without the RAR tool") { settings(PreviewFixtures.settings(rarVersion: nil)) },
    ]

    static let prompts: [PreviewEntry] = [
        PreviewEntry("Question associations") {
            AppKitPreview { PromptController(model: .question(Associations.question(firstLaunch: false)), localization: $0) }
        },
        PreviewEntry("Question not again") {
            AppKitPreview { PromptController(model: .question(QuickActions.placementQuestion), localization: $0) }
        },
        PreviewEntry("Question update") {
            AppKitPreview { PromptController(model: .question(UpdateChecker.question(latest: "1.1.0")), localization: $0) }
        },
        PreviewEntry("Error with details") {
            AppKitPreview {
                PromptController(model: .error(title: .key("extract_failed_title"), detail: "Yedek.7z: CRC Failed",
                                               details: "ERROR: Data Error : belgeler/rapor.pdf\n"
                                                   + "ERROR: CRC Failed : belgeler/tablo.numbers\n\nArchives with Errors: 1"),
                                 localization: $0)
            }
        },
        PreviewEntry("Information") {
            AppKitPreview {
                PromptController(model: .info(title: .key("test_passed_title"), detail: .key("test_passed_message", "Yedek.7z")),
                                 localization: $0)
            }
        },
        PreviewEntry("Password") {
            AppKitPreview { PromptController(model: .password(archiveName: "Yedek.7z", wrong: false), localization: $0) }
        },
        PreviewEntry("Overwrite") {
            AppKitPreview {
                PromptController(model: .overwrite(existing: ["rapor.pdf", "tablo.numbers"], dest: "/Users/me/Masaüstü"), localization: $0)
            }
        },
    ]

    static let archiveWindow: [PreviewEntry] = [
        PreviewEntry("Archive window empty", size: CGSize(width: 900, height: 520)) { ArchiveWindowView(archive: PreviewArchives.empty()) },
        PreviewEntry("Archive window", size: CGSize(width: 900, height: 520)) { ArchiveWindowView(archive: PreviewArchives.window()) },
        PreviewEntry("Archive window no matches", size: CGSize(width: 900, height: 520)) {
            ArchiveWindowView(archive: PreviewArchives.window(selecting: nil, filter: "xyz"))
        },
        PreviewEntry("Archive window preview", size: CGSize(width: 900, height: 520)) {
            ArchiveWindowView(archive: PreviewArchives.window(showingPreview: true))
        },
        PreviewEntry("Archive window preview of the archive", size: CGSize(width: 900, height: 520)) {
            ArchiveWindowView(archive: PreviewArchives.window(selecting: nil, showingPreview: true))
        },
        PreviewEntry("Archive window inside a folder", size: CGSize(width: 900, height: 520)) {
            ArchiveWindowView(archive: PreviewArchives.window(selecting: "IMG_2040.MOV", inside: "Fotoğraflar 2025/DCIM"))
        },
    ]

    private static func settings(_ model: SettingsModel) -> some View {
        AppKitPreview { SettingsController(model: model, localization: $0) }
    }

    private static func compressForm(_ model: CompressFormModel) -> some View {
        AppKitPreview { CompressFormController(model: model, localization: $0) }
    }

    private static func progressView(_ model: OperationProgress, showsDetails: Bool = false) -> some View {
        AppKitPreview {
            OperationProgressController(model: model, icon: ProgressWindow.icon(for: model.archive),
                                        showsDetails: showsDetails, localization: $0)
        }
    }
}
#endif
