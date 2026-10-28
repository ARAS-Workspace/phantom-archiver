import Foundation
import Observation

/// What the About window names, fixed for a build.
struct AboutIdentity: Equatable {
    var name: String
    var version: String
    var copyright: String
    var repository: URL
    /// 7-Zip's own copyright notice, from its licence: "7-Zip Copyright (C) 1999-2026 Igor Pavlov."
    var sevenZipNotice: String
    /// Where 7-Zip's source is: the fork the app's library is built from
    var sevenZipSource = AppDelegate.sevenZipSource

    /// This build's: the name, version and copyright in Info.plist, this distribution's repository, and the notice in
    /// the 7-Zip licence the app carries.
    @MainActor static var bundled: AboutIdentity {
        let licence = Bundle.main.url(forResource: LicenceDocument.sevenZip.resource, withExtension: nil)
            .flatMap { try? String(contentsOf: $0, encoding: .utf8) } ?? ""
        return AboutIdentity(name: AppInfo.name, version: AppInfo.version, copyright: AppInfo.copyright,
                             repository: AppDelegate.repository, sevenZipNotice: sevenZipNotice(in: licence) ?? "")
    }

    /// The first line of `licence` that starts "7-Zip Copyright", without the spaces around it.
    static func sevenZipNotice(in licence: String) -> String? {
        licence.split(whereSeparator: \.isNewline).lazy
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .first { $0.hasPrefix("7-Zip Copyright") }
    }
}

/// One line of the About window, top to bottom.
enum AboutLine: Hashable {
    case name(String)
    case detail(String)
    /// A page, under the text the line shows.
    case link(String, URL)
    /// A notice, with a link to the licence it is under: 7-Zip's, which section 6 of the LGPL asks the app to show.
    case notice(String, link: String, licence: LicenceDocument)
    /// The page of the source of what the notice is about, under the notice: 7-Zip's, which section 6 of the LGPL asks
    /// an app that links it statically to offer.
    case source(String, URL)
}

/// The About window's model: the lines it shows in a language, and what a click on one of them does. Pages open
/// through Dialogs.openInBrowser, licences in the Licences window.
@Observable @MainActor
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

    /// A link and a source open their page, and a notice its licence; the other lines do nothing.
    func open(_ line: AboutLine) {
        switch line {
        case .link(_, let page), .source(_, let page): openPage(page)
        case .notice(_, _, let licence): showLicence(licence)
        case .name, .detail: break
        }
    }

    /// The Licences button: the window opens on the app's own licence.
    func showLicences() { showLicence(.app) }
}
