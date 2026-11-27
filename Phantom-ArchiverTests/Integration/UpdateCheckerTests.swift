import XCTest
@testable import PhantomArchiver

/// The app's version is plain SemVer and its releases are tagged mac-v<version>; the update check reads the version a
/// tag names and orders versions by their three release numbers.
final class UpdateCheckerTests: XCTestCase {
    private let keys = [UpdateChecker.skipKey, UpdateChecker.lastCheckKey]
    private var saved: [String: Any] = [:]

    override func setUp() {
        for key in keys { saved[key] = Prefs.defaults.object(forKey: key) }
        setDebugAnswers()
    }

    override func tearDown() {
        clearDebugAnswers()
        for key in keys { Prefs.defaults.set(saved[key], forKey: key) }
    }

    private let release: [String: Any] = [
        "tag_name": "mac-v9.9.9",
        "html_url": "https://github.com/ARAS-Workspace/MacRAR/releases/tag/mac-v9.9.9",
        "body": "## Phantom-Archiver 9.9.9\n- a line only the release page shows",
    ]

    func testReleaseTagsNameTheirVersion() {
        for tag in ["mac-v1.2.3", "v1.2.3", "1.2.3"] {
            XCTAssertEqual(UpdateChecker.version(fromTag: tag), "1.2.3", tag)
        }
    }

    /// Each pair is newer, then older, and each pair after it the same release: a pre-release part, build metadata or a
    /// number left out leaves the release numbers as they are.
    func testVersionsAreOrderedByTheirReleaseNumbers() {
        let ordered = [("1.0.1", "1.0.0"), ("1.1.0", "1.0.9"), ("1.10.0", "1.9.9"), ("2.0.0", "1.99.99"), ("1.0.0", "0.0.0"),
                       ("1.0.1-rc.1", "1.0.0"), ("1.0.1+build.2", "1.0.0"), ("1.2.1", "1.2")]
        for (newer, older) in ordered {
            XCTAssertTrue(UpdateChecker.isNewer(newer, than: older), "\(newer) after \(older)")
            XCTAssertFalse(UpdateChecker.isNewer(older, than: newer), "\(older) after \(newer)")
        }
        for (one, other) in [("1.0.0", "1.0.0"), ("1.0.0-rc.1", "1.0.0"), ("1.0.0+build.2", "1.0.0"), ("1.2.0", "1.2")] {
            XCTAssertFalse(UpdateChecker.isNewer(one, than: other), "\(one) after \(other)")
            XCTAssertFalse(UpdateChecker.isNewer(other, than: one), "\(other) after \(one)")
        }
    }

    /// The version is CFBundleShortVersionString alone, three numbers.
    func testTheBundleCarriesItsVersion() throws {
        let version = try XCTUnwrap(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String)
        XCTAssertNotNil(version.range(of: #"^\d+\.\d+\.\d+$"#, options: .regularExpression), version)
        XCTAssertEqual(AppInfo.version, version)
    }

    /// The repository also holds the releases made before this app's own, tagged mac-v<release>+ARAS.Patch.<n>; however
    /// high their release numbers, the update check never offers one.
    func testAPatchRoundReleaseIsNeverOfferedIsAKnownIssue() {
        withEnvironment([.version: "0.0.0"]) {
            let output = printed { UpdateChecker.handle(release: ["tag_name": "mac-v1.4.2+ARAS.Patch.5"], manual: true) }
            XCTExpectFailure("SemVer reads +ARAS.Patch.5 as build metadata, so 1.4.2 is newer than 0.0.0")
            XCTAssertTrue(output.contains(loc.t("update_up_to_date_message", "0.0.0")), output)
        }
    }

    /// The update alert names the new version and the one in use, without the release notes, and its first button
    /// opens the new version's release page, where its DMGs are listed first.
    func testTheUpdateAlertOpensTheNewVersionsReleasePage() {
        withEnvironment([.version: "1.0.0", .update: "download"]) {
            let output = printed { UpdateChecker.handle(release: release, manual: true) }
            XCTAssertTrue(output.contains(loc.t("update_available_title", "9.9.9")), output)
            XCTAssertTrue(output.contains(loc.t("update_available_message", "1.0.0")), output)
            XCTAssertFalse(output.contains("only the release page shows"), "the alert shows the release notes")
            XCTAssertTrue(output.contains("open https://github.com/ARAS-Workspace/MacRAR/releases/tag/mac-v9.9.9"), output)
        }
        let question = UpdateChecker.question(latest: "9.9.9")
        XCTAssertEqual(question.buttons.map { $0.read(loc) },
                       [loc.t("update_open_download_page"), loc.t("later"), loc.t("update_skip_version")])
    }

    /// Without the address GitHub gives, the page of the release's tag opens; it used to be the latest release's.
    func testWithoutAnAddressTheTagsPageOpens() {
        let tag = "mac-v9.9.9"
        XCTAssertEqual(UpdateChecker.page(of: ["tag_name": tag], tag: tag).absoluteString,
                       "https://github.com/ARAS-Workspace/MacRAR/releases/tag/mac-v9.9.9")
        XCTAssertEqual(UpdateChecker.page(of: release, tag: tag).absoluteString, release["html_url"] as? String)
    }

    /// The address GitHub gives opens only when it is a page of the app's repository on github.com over https; a file,
    /// another scheme, host or repository opens the release's tag page instead. Any address the answer held opened as
    /// it was, with the app or file a scheme or path names.
    func testOnlyAPageOfTheAppsRepositoryOpens() {
        let tag = "mac-v9.9.9"
        let tagPage = "https://github.com/\(UpdateChecker.repo)/releases/tag/mac-v9.9.9"
        let foreign = [
            "file:///Users/u/Downloads/update.terminal", "someapp://open", "http://github.com/\(UpdateChecker.repo)/releases/tag/v9.9.9",
            "https://github.com.example.net/\(UpdateChecker.repo)/releases/tag/v9.9.9", "https://example.net/\(UpdateChecker.repo)/",
            "https://github.com@example.net/\(UpdateChecker.repo)/", "https://github.com/someone/MacRAR/releases/tag/v9.9.9",
            "https://github.com/\(UpdateChecker.repo)x/releases/tag/v9.9.9",
        ]
        for given in foreign {
            XCTAssertEqual(UpdateChecker.page(of: ["html_url": given], tag: tag).absoluteString, tagPage, given)
        }
        let own = "https://github.com/\(UpdateChecker.repo)/releases/tag/v9.9.9"
        XCTAssertEqual(UpdateChecker.page(of: ["html_url": own], tag: tag).absoluteString, own)
    }
}
