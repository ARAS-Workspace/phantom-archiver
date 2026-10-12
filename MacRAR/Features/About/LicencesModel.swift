import Foundation
import Observation

/// The Licences window's model: the texts the app carries and the one shown.
@Observable @MainActor
final class LicencesModel: HostedModel {
    var selection: LicenceDocument
    @ObservationIgnored let texts: [LicenceDocument: String]

    init(selection: LicenceDocument = .app, texts: [LicenceDocument: String]) {
        self.selection = selection
        self.texts = texts
    }

    var text: String { texts[selection] ?? "" }

    /// A text's name in the menu: the app, 7-Zip and the LGPL by their own names, the third-party notices in `loc`'s
    /// language.
    func title(_ document: LicenceDocument, loc: LocalizationManager) -> String {
        switch document {
        case .app: return AppInfo.name
        case .thirdParty: return loc.t("licence_third_party")
        case .sevenZip: return "7-Zip"
        case .lgpl: return "GNU LGPL 2.1"
        }
    }

    /// The texts in `bundle`'s resources; one that cannot be read is left out.
    static func bundled(_ bundle: Bundle = .main) -> [LicenceDocument: String] {
        var texts: [LicenceDocument: String] = [:]
        for document in LicenceDocument.allCases {
            guard let url = bundle.url(forResource: document.resource, withExtension: nil),
                  let text = try? String(contentsOf: url, encoding: .utf8)
            else { continue }
            texts[document] = text
        }
        return texts
    }
}
