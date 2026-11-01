import Foundation

/// The com.apple.quarantine an item carries, read as the tests check what an extraction passes on from a downloaded
/// archive and what an installed RAR tool no longer has.
enum Quarantine {
    private static let attr = "com.apple.quarantine"

    static func value(of path: String) -> Data? {
        let size = getxattr(path, attr, nil, 0, 0, 0)
        guard size > 0 else { return nil }
        var data = Data(count: size)
        let read = data.withUnsafeMutableBytes { getxattr(path, attr, $0.baseAddress, size, 0, 0) }
        return read > 0 ? data.prefix(read) : nil
    }
}
