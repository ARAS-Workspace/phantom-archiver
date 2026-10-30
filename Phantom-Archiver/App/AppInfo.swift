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
}
