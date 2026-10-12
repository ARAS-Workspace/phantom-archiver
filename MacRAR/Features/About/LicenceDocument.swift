/// The texts the app carries in its resources, copied there by the build ("Copy the licences" in project.yml), in the
/// order the Licences window lists them.
enum LicenceDocument: String, CaseIterable, Identifiable {
    case app, thirdParty, sevenZip, lgpl

    var id: Self { self }

    /// The text's name in the app's resources.
    var resource: String {
        switch self {
        case .app: return "LICENSE"
        case .thirdParty: return "THIRD_PARTY_LICENSES"
        case .sevenZip: return "7zip-license.txt"
        case .lgpl: return "lgpl-2.1.txt"
        }
    }
}
