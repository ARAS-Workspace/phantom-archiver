import SwiftUI
import XCTest
@testable import PhantomArchiver

/// About names the app, its version and copyright and this distribution's repository, and shows the one third-party
/// notice section 6 of the LGPL asks for, 7-Zip's, with a link that opens the LGPL text. The menu's About item opens
/// it, unseen; its pages print under the debug answers; its view follows the language in its environment. The
/// language managers are the tests' own, over one suite of the class's own, so the app's language is left alone.
@MainActor
final class AboutTests: XCTestCase {
    private let suiteName = "Phantom-ArchiverTests-AboutTests"
    private var defaults: UserDefaults!

    override func setUpWithError() throws {
        defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defaults.removePersistentDomain(forName: suiteName)
        setDebugAnswers()
    }

    override func tearDown() {
        AboutWindows.about?.dismiss()
        AboutWindows.licences?.dismiss()
        clearDebugAnswers()
        defaults.removePersistentDomain(forName: suiteName)
        defaults = nil
    }

    private func manager(_ language: LocalizationManager.Language) -> LocalizationManager {
        LocalizationManager(defaults: defaults, environment: [DebugVariable.language.rawValue: language.rawValue])
    }

    private func text(_ key: String, in language: LocalizationManager.Language) throws -> String {
        let url = try XCTUnwrap(Bundle.main.url(forResource: language.rawValue, withExtension: "json", subdirectory: "translations"))
        return try XCTUnwrap(JSONDecoder().decode([String: String].self, from: Data(contentsOf: url))[key], key)
    }

    /// A model whose links go nowhere, of this build's identity unless another is given.
    private func model(_ identity: AboutIdentity? = nil) -> AboutModel {
        AboutModel(identity: identity ?? .bundled, openPage: { _ in }, showLicence: { _ in })
    }

    /// The model of the About window the app shows.
    private func shownModel() throws -> AboutModel {
        AboutWindows.showAbout()
        return try XCTUnwrap(AboutWindows.about).model
    }

    func testAboutNamesTheAppItsVersionAndCopyright() throws {
        let copyright = try XCTUnwrap(Bundle.main.object(forInfoDictionaryKey: "NSHumanReadableCopyright") as? String)
        XCTAssertEqual(Array(model().lines(manager(.en)).prefix(4)), [
            .name(AppInfo.name),
            .detail(String(format: try text("about_version", in: .en), AppInfo.version)),
            .detail(copyright),
            .link("github.com/\(UpdateChecker.repo)", AppDelegate.repository),
        ])
    }

    /// Info.plist names this distribution's copyright holder, About shows it, and the licence the app carries names the
    /// same holder.
    func testTheAppNamesItsCopyrightHolder() throws {
        let holder = "\u{A9} 2026 R\u{131}za Emre ARAS"
        XCTAssertEqual(Bundle.main.object(forInfoDictionaryKey: "NSHumanReadableCopyright") as? String, holder)
        XCTAssertEqual(AboutIdentity.bundled.copyright, holder)
        XCTAssertTrue(try bundledLicence().contains("\nCopyright (c) 2026 R\u{131}za Emre ARAS <"))
    }

    /// About credits only this distribution's holder and 7-Zip, in both languages. The licence the app carries keeps
    /// Mesut Çevik's line, which is what lets About leave it out.
    func testAboutCreditsOnlyTheHolderAnd7ZipWhileTheLicenceKeepsTheOriginalLine() throws {
        for language in [LocalizationManager.Language.en, .tr] {
            let shown = model().lines(manager(language)).flatMap { line -> [String] in
                switch line {
                case .name(let text), .detail(let text): return [text]
                case let .link(text, page), let .source(text, page): return [text, page.absoluteString]
                case let .notice(text, link, _): return [text, link]
                }
            }
            for text in shown {
                XCTAssertFalse(text.contains("Mesut") || text.contains("mstcvk"), "\(language): \(text)")
            }
        }
        XCTAssertTrue(try bundledLicence().contains("\nCopyright (c) 2026 Mesut \u{C7}evik (github.com/mstcvk)\n"))
    }

    private func bundledLicence() throws -> String {
        try String(contentsOf: try XCTUnwrap(Bundle.main.url(forResource: "LICENSE", withExtension: nil)), encoding: .utf8)
    }

    /// 7-Zip's notice is a whole line of its licence, and the links to the LGPL and to 7-Zip's source are in the app's
    /// language. Nothing follows: the unRAR credit is in 7-Zip's licence, under About > Licences.
    func testAboutShows7ZipsNoticeAndALinkToTheLgplInBothLanguages() throws {
        let notice = AboutIdentity.bundled.sevenZipNotice
        let licence = try String(contentsOf: Repository.root.appendingPathComponent("Libraries/SevenZipKit/LICENSE"), encoding: .utf8)
        XCTAssertTrue(licence.components(separatedBy: .newlines).map { $0.trimmingCharacters(in: .whitespaces) }.contains(notice), notice)
        XCTAssertTrue(notice.hasPrefix("7-Zip Copyright (C) ") && notice.hasSuffix(" Igor Pavlov."), notice)
        for language in [LocalizationManager.Language.en, .tr] {
            XCTAssertEqual(Array(model().lines(manager(language)).dropFirst(4)),
                           [.notice(notice, link: try text("about_lgpl", in: language), licence: .lgpl),
                            .source(try text("about_sevenzip_source", in: language), AppDelegate.sevenZipSource)], "\(language)")
        }
    }

    /// The notice's link opens the Licences window, unseen, on the LGPL text; the Licences button brings the same
    /// window to the app's own licence.
    func testTheLgplLinkOpensTheLgplText() throws {
        let model = try shownModel()
        model.open(try XCTUnwrap(model.lines(loc).first { if case .notice = $0 { true } else { false } }))
        let licences = try XCTUnwrap(AboutWindows.licences)
        let window = try XCTUnwrap(licences.window)
        XCTAssertTrue(window.isVisible)
        XCTAssertEqual(window.alphaValue, 0)
        XCTAssertEqual(window.title, loc.t("licences_title"))
        XCTAssertEqual(licences.model.selection, .lgpl)
        let lgpl = try String(contentsOf: Repository.root.appendingPathComponent("Libraries/SevenZipKit/copying.txt"), encoding: .utf8)
        XCTAssertEqual(licences.model.text, lgpl)
        model.showLicences()
        XCTAssertTrue(AboutWindows.licences === licences)
        XCTAssertEqual(licences.model.selection, .app)
    }

    func testTheRepositoryLinkGoesThroughTheDebugAnswers() throws {
        let model = try shownModel()
        let link = try XCTUnwrap(model.lines(loc).first { if case .link = $0 { true } else { false } })
        XCTAssertEqual(printed { model.open(link) }, "open \(AppDelegate.repository.absoluteString)\n")
    }

    /// About offers 7-Zip's source, as section 6 of the LGPL asks of an app that links it statically: one of its lines
    /// opens the repository of the release the app is built with, through the debug answers.
    func testAboutOpens7ZipsSource() throws {
        let model = try shownModel()
        let repository = try BundledLicencesTests.sevenZipRelease().repository
        let opened = model.lines(loc).map { line in printed { model.open(line) } }
        XCTAssertTrue(opened.contains("open \(repository)\n"), "\(opened)")

        // The window draws it as a link, which opens the page when pressed
        let window = try XCTUnwrap(AboutWindows.about?.window)
        XCTAssertTrue(Hosting.wakeAccessibility(of: window))
        let pressed = printed { XCTAssertTrue(Hosting.press(loc.t("about_sevenzip_source"), in: window)) }
        XCTAssertEqual(pressed, "open \(repository)\n")
    }

    /// The app menu's first item, sent as AppKit sends it, opens About unseen, registered and titled in the app's
    /// language. Sent again, the same window comes forward where it is.
    func testTheAboutMenuItemOpensTheAboutWindow() throws {
        let item = try XCTUnwrap(NSApp.mainMenu?.items.first?.submenu?.items.first)
        XCTAssertEqual(Command(sender: item), .showAbout)
        XCTAssertTrue(NSApp.sendAction(.performCommand, to: item.target, from: item))
        let about = try XCTUnwrap(AboutWindows.about)
        let window = try XCTUnwrap(about.window)
        XCTAssertTrue(window.isVisible)
        XCTAssertEqual(window.alphaValue, 0)
        XCTAssertTrue(HostWindow.registered.contains { $0 === about })
        XCTAssertEqual(window.title, loc.t("menu_about", AppInfo.name))
        window.setFrameOrigin(NSPoint(x: window.frame.minX + 40, y: window.frame.minY + 30))
        let moved = window.frame.origin
        XCTAssertTrue(NSApp.sendAction(.performCommand, to: item.target, from: item))
        XCTAssertTrue(AboutWindows.about === about)
        XCTAssertEqual(window.frame.origin, moved)
    }

    /// Both windows are titled in the app's language, and take the other one when it changes while they are open. The
    /// test switches the app's own language, so it puts back the language and the saved choice it found.
    func testTheTitlesFollowTheAppsLanguage() throws {
        let original = loc.current, saved = UserDefaults.standard.object(forKey: LocalizationManager.defaultsKey)
        defer {
            loc.current = original
            UserDefaults.standard.set(saved, forKey: LocalizationManager.defaultsKey)
        }
        AboutWindows.showAbout()
        AboutWindows.showLicences(.app)
        let about = try XCTUnwrap(AboutWindows.about?.window), licences = try XCTUnwrap(AboutWindows.licences?.window)
        for language in [original, original == .tr ? .en : .tr] {
            loc.current = language
            XCTAssertEqual(about.title, try text("menu_about", in: language).replacingOccurrences(of: "%@", with: AppInfo.name))
            XCTAssertEqual(licences.title, try text("licences_title", in: language))
        }
    }

    /// Two identities that differ only in the notice draw differently.
    func testWhatAboutSaysReachesTheScreen() throws {
        let english = manager(.en)
        var other = AboutIdentity.bundled
        other.sevenZipNotice = "7-Zip Copyright (C) 1999-2099 Igor Pavlov."
        let bundled = try Hosting.image(AboutView(model: model()).environment(english))
        XCTAssertFalse(Hosting.same(bundled, try Hosting.image(AboutView(model: model(other)).environment(english))),
                       "the notice is not drawn")
    }

    /// Switched to Turkish while it is up, the view draws what a view made in Turkish draws.
    func testAboutDrawsTheLanguageChosenWhileItIsOpen() throws {
        let switching = manager(.en)
        let view = Hosting.view(AboutView(model: model()).environment(switching))
        let english = try Hosting.image(of: view)
        switching.current = .tr
        let switched = try Hosting.image(of: view)
        let turkish = try Hosting.image(AboutView(model: model()).environment(manager(.tr)))
        XCTAssertFalse(Hosting.same(english, turkish), "both languages draw the same")
        assertSameImage(switched, turkish, "About switched to Turkish")
    }
}
