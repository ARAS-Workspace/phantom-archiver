import Foundation

func isDirectoryPath(_ path: String) -> Bool {
    var isDir: ObjCBool = false
    return FileManager.default.fileExists(atPath: path, isDirectory: &isDir) && isDir.boolValue
}

let compoundExtensions = ["tar.gz", "tar.xz", "tar.bz2", "tar.zst"]

/// @witness PathsTests
/// @witness CompressOperationTests.testATakenNameOffersANewNameOrCancel
func uniquePath(_ path: String, taken: (String) -> Bool = { FileManager.default.fileExists(atPath: $0) }) -> String {
    guard taken(path) else { return path }
    let ns = path as NSString
    let dir = ns.deletingLastPathComponent
    let name = ns.lastPathComponent
    let compound = compoundExtensions.first { name.count > $0.count + 1 && name.lowercased().hasSuffix("." + $0) }
    let ext = compound.map { String(name.suffix($0.count)) } ?? ns.pathExtension
    let base = ext.isEmpty ? name : String(name.dropLast(ext.count + 1))
    var i = 2
    while true {
        let candidate = (dir as NSString).appendingPathComponent(ext.isEmpty ? "\(base) \(i)" : "\(base) \(i).\(ext)")
        if !taken(candidate) { return candidate }
        i += 1
    }
}
