import Foundation
import Observation

/// @witness AboutTests.testAboutNamesTheAppItsVersionAndCopyright
/// @witness AboutTests.testTheAppNamesItsCopyrightHolder
struct AboutIdentity: Equatable {
    var name: String
    var version: String
    var copyright: String
    var repository: URL
    var sevenZipNotice: String
    var sevenZipSource = AppDelegate.sevenZipSource

    @MainActor static var bundled: AboutIdentity {
        let licence = Bundle.main.url(forResource: LicenceDocument.sevenZip.resource, withExtension: nil)
            .flatMap { try? String(contentsOf: $0, encoding: .utf8) } ?? ""
        return AboutIdentity(name: AppInfo.name, version: AppInfo.version, copyright: AppInfo.copyright,
                             repository: AppDelegate.repository, sevenZipNotice: sevenZipNotice(in: licence) ?? "")
    }

    /// @witness AboutTests.testAboutCreditsOnlyTheHolderAnd7ZipWhileTheLicenceKeepsTheOriginalLine
    /// @witness AboutTests.testAboutShows7ZipsNoticeAndALinkToTheLgplInBothLanguages
    static func sevenZipNotice(in licence: String) -> String? {
        licence.split(whereSeparator: \.isNewline).lazy
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .first { $0.hasPrefix("7-Zip Copyright") }
    }
}

enum AboutLine: Hashable {
    case name(String)
    case detail(String)
    case link(String, URL)
    case notice(String, link: String, licence: LicenceDocument)
    case source(String, URL)
}

@Observable @MainActor
/// @witness AboutTests
final class AboutModel: HostedModel {
    @ObservationIgnored let identity: AboutIdentity
    @ObservationIgnored private let openPage: @MainActor (URL) -> Void
    @ObservationIgnored private let showLicence: @MainActor (LicenceDocument) -> Void

    init(identity: AboutIdentity, openPage: @escaping @MainActor (URL) -> Void,
         showLicence: @escaping @MainActor (LicenceDocument) -> Void) {
        self.identity = identity
        self.openPage = openPage
        self.showLicence = showLicence
    }

    func lines(_ loc: LocalizationManager) -> [AboutLine] {
        [
            .name(identity.name),
            .detail(loc.t("about_version", identity.version)),
            .detail(identity.copyright),
            .link((identity.repository.host ?? "") + identity.repository.path, identity.repository),
            .notice(identity.sevenZipNotice, link: loc.t("about_lgpl"), licence: .lgpl),
            .source(loc.t("about_sevenzip_source"), identity.sevenZipSource),
        ]
    }

    /// @witness AboutTests.testTheLgplLinkOpensTheLgplText
    /// @witness AboutTests.testTheRepositoryLinkGoesThroughTheDebugAnswers
    /// @witness AboutTests.testAboutOpens7ZipsSource
    func open(_ line: AboutLine) {
        switch line {
        case .link(_, let page), .source(_, let page): openPage(page)
        case .notice(_, _, let licence): showLicence(licence)
        case .name, .detail: break
        }
    }

    func showLicences() { showLicence(.app) }
}
