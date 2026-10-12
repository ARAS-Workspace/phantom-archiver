import SwiftUI
import XCTest
@testable import MacRAR

/// The Licences window shows the four texts the app carries, as the repository has them, under tabs named in the
/// app's language, and draws the one chosen. The app's licence keeps the original copyright line, and 7-Zip's carries
/// the unRAR restriction, which About does not repeat. The language managers save to one suite of the class's own.
@MainActor
final class LicencesTests: XCTestCase {
    private let suiteName = "MacRARTests-LicencesTests"
    private var defaults: UserDefaults!

    override func setUpWithError() throws {
        defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defaults.removePersistentDomain(forName: suiteName)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suiteName)
        defaults = nil
    }

    /// Each text and the repository file the build copies it from.
    private let sources: [LicenceDocument: String] = [
        .app: "LICENSE",
        .thirdParty: "THIRD_PARTY_LICENSES",
        .sevenZip: "Libraries/SevenZipKit/LICENSE",
        .lgpl: "Libraries/SevenZipKit/copying.txt",
    ]

    private func manager(_ language: LocalizationManager.Language) -> LocalizationManager {
        LocalizationManager(defaults: defaults, environment: ["MACRAR_LANG": language.rawValue])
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
            let manager = manager(language)
            XCTAssertEqual(LicenceDocument.allCases.map { model.title($0, loc: manager) },
                           [AppInfo.name, try XCTUnwrap(strings["licence_third_party"]), "7-Zip", "GNU LGPL 2.1"], "\(language)")
        }
    }

    /// Two models that differ only in the chosen text draw differently under the same tabs, and a view whose choice
    /// changes draws what a view made with that choice draws.
    func testTheChosenTextReachesTheScreen() throws {
        let english = manager(.en), size = CGSize(width: 640, height: 480)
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

    /// After a live language switch the tabs draw as they do in a view made in that language. SwiftUI keeps the
    /// segmented control's first width (measured in an unseen window: from Turkish to English it stays 680 pt for
    /// labels that need 564, from English to Turkish 564 for labels that need 680), so the English tabs spread over
    /// the width and the Turkish ones are squeezed.
    func testTheTabsFollowALiveLanguageSwitchIsAKnownIssue() throws {
        let size = CGSize(width: 640, height: 120)
        for (from, to) in [(LocalizationManager.Language.tr, LocalizationManager.Language.en), (.en, .tr)] {
            let switching = manager(from)
            let host = Hosting.view(LicencesView(model: LicencesModel(texts: [:])).environment(switching))
            _ = try Hosting.image(of: host, size: size)
            switching.current = to
            let switched = try Hosting.image(of: host, size: size)
            let made = try Hosting.image(LicencesView(model: LicencesModel(texts: [:])).environment(manager(to)), size: size)
            XCTExpectFailure("the segmented tabs keep the width of the language they were made in") {
                assertSameImage(switched, made, "\(from) to \(to)")
            }
        }
    }
}
