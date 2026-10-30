/// @witness BundledLicencesTests.testTheAppCarriesItsLicencesByteForByte
enum LicenceDocument: String, CaseIterable, Identifiable {
    case app, thirdParty, sevenZip, lgpl

    var id: Self { self }

    var resource: String {
        switch self {
        case .app: return "LICENSE"
        case .thirdParty: return "THIRD_PARTY_LICENSES"
        case .sevenZip: return "7zip-license.txt"
        case .lgpl: return "lgpl-2.1.txt"
        }
    }
}
