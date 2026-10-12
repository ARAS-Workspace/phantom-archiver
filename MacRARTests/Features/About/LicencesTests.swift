import SwiftUI
import XCTest
@testable import MacRAR

/// The Licences window shows the four texts the app carries, as the repository has them, under tabs named in the
/// app's language, and draws the one chosen. The app's licence keeps the original copyright line, and 7-Zip's carries
/// the unRAR restriction, which About does not repeat.
@MainActor
final class LicencesTests: XCTestCase {
    /// Each text and the repository file the build copies it from.
    private let sources: [LicenceDocument: String] = [
        .app: "LICENSE",
        .thirdParty: "THIRD_PARTY_LICENSES",
        .sevenZip: "Libraries/SevenZipKit/LICENSE",
        .lgpl: "Libraries/SevenZipKit/copying.txt",
    ]

    /// A manager that reads its language from the environment and is never told another, so it writes nothing.
    private func manager(_ language: LocalizationManager.Language) throws -> LocalizationManager {
        LocalizationManager(defaults: try XCTUnwrap(UserDefaults(suiteName: "MacRARTests-LicencesTests")),
                            environment: ["MACRAR_LANG": language.rawValue])
    }

    func testLicencesShowsEveryTextTheAppCarries() throws {
        let model = LicencesModel(texts: LicencesModel.bundled())
        XCTAssertEqual(model.selection, .app)
        for document in LicenceDocument.allCases {
            let source = try XCTUnwrap(sources[document])
            model.selection = document
            XCTAssertEqual(model.text, try String(contentsOf: Repository.root.appendingPathComponent(source), encoding: .utf8), source)
        }
        XCTAssertTrue(model.texts[.app]?.contains("\nCopyright (c) 2026 Mesut \u{C7}evik (github.com/mstcvk)\n") ?? false)
        let sevenZip = try XCTUnwrap(model.texts[.sevenZip])
        XCTAssertTrue(sevenZip.contains("unRAR license restriction") && sevenZip.contains("Alexander Roshal"))
    }

    func testTheTabsAreNamedInTheAppsLanguage() throws {
        let model = LicencesModel(texts: [:])
        for language in [LocalizationManager.Language.en, .tr] {
            let url = try XCTUnwrap(Bundle.main.url(forResource: language.rawValue, withExtension: "json", subdirectory: "translations"))
            let strings = try JSONDecoder().decode([String: String].self, from: Data(contentsOf: url))
            let manager = try manager(language)
            XCTAssertEqual(LicenceDocument.allCases.map { model.title($0, loc: manager) },
                           [AppInfo.name, try XCTUnwrap(strings["licence_third_party"]), "7-Zip", "GNU LGPL 2.1"], "\(language)")
        }
    }

    /// Two models that differ only in the chosen text draw differently under the same tabs, and a view whose choice
    /// changes draws what a view made with that choice draws.
    func testTheChosenTextReachesTheScreen() throws {
        let english = try manager(.en), size = CGSize(width: 640, height: 480)
        func view(_ model: LicencesModel) -> NSView { Hosting.view(LicencesView(model: model).environment(english)) }
        var texts = LicencesModel.bundled()
        let bundled = try Hosting.image(of: view(LicencesModel(selection: .lgpl, texts: texts)), size: size)
        texts[.lgpl] = "Another text"
        let other = try Hosting.image(of: view(LicencesModel(selection: .lgpl, texts: texts)), size: size)
        XCTAssertFalse(Hosting.same(bundled, other), "the chosen text is not drawn")

        let model = LicencesModel(selection: .lgpl, texts: LicencesModel.bundled())
        let switching = view(model)
        _ = try Hosting.image(of: switching, size: size)
        model.selection = .app
        let made = try Hosting.image(of: view(LicencesModel(selection: .app, texts: LicencesModel.bundled())), size: size)
        assertSameImage(try Hosting.image(of: switching, size: size), made, "Licences switched to the app's licence")
    }
}
