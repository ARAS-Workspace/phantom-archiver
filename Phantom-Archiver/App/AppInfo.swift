import Foundation

/// @witness AboutTests.testAboutNamesTheAppItsVersionAndCopyright
/// @witness UpdateCheckerTests.testTheBundleCarriesItsVersion
enum AppInfo {
    static let name: String = Bundle.main.object(forInfoDictionaryKey: "CFBundleName") as? String ?? "Phantom-Archiver"
    static let version: String = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
    static let copyright: String = Bundle.main.object(forInfoDictionaryKey: "NSHumanReadableCopyright") as? String ?? ""
    static let realHome: String = {
        if let pw = getpwuid(getuid()), let dir = pw.pointee.pw_dir { return String(cString: dir) }
        return NSHomeDirectory()
    }()
    static func abbreviate(_ path: String) -> String {
        path == realHome ? "~" : (path.hasPrefix(realHome + "/") ? "~" + path.dropFirst(realHome.count) : path)
    }
    static var supportDir: String {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!.path
        return (base as NSString).appendingPathComponent(name)
    }

    // MARK: - Links

    enum HelpPage {
        case readme
        case changelog
    }

    static let repository = URL(string: "https://github.com/\(UpdateChecker.repo)")!
    /// @witness AboutTests.testAboutShows7ZipsNoticeAndALinkToTheLgplInBothLanguages
    /// @witness BundledLicencesTests.testTheThirdPartyNoticesDescribeThe7ZipItLinks
    static let sevenZipSource = URL(string: "https://github.com/ARAS-Workspace/7zip-lib")!

    /// @witness MenuBarTests.testTheHelpMenuOpensTheReadmeInTheAppsLanguageAndTheChangelog
    static func helpPage(_ page: HelpPage, language: LocalizationManager.Language) -> URL {
        switch page {
        case .readme:
            return repository.appendingPathComponent(language == .tr ? "blob/main/README_TR.md" : "blob/main/README.md")
        case .changelog:
            return repository.appendingPathComponent("blob/main/CHANGELOG")
        }
    }
}
