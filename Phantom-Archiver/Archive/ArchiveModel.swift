import Foundation

enum ArchiveKind {
    case rar
    case other
}

struct ArchiveEntry {
    var name: String
    var isDirectory: Bool
    var size: Int64 = 0
    var packedSize: Int64 = 0
    var ratio: String = ""
    var mtime: String = ""
    var crc: String = ""
    var encrypted: Bool = false
    var attributes: String = ""
    var compression: String = ""

    var displayName: String { (name as NSString).lastPathComponent }
    var parentPath: String { (name as NSString).deletingLastPathComponent }
}

struct ArchiveInfo {
    var path: String
    var kind: ArchiveKind
    var details: String
    var entries: [ArchiveEntry]
    var headersEncrypted: Bool = false
    var type: String = ""
    var tarCompressed: Bool = false

    var hasEncryptedFiles: Bool { headersEncrypted || entries.contains { $0.encrypted } }
    var isSolid: Bool { details.contains("solid") }
    var fileCount: Int { entries.filter { !$0.isDirectory }.count }
    var totalSize: Int64 { entries.reduce(0) { $0 + $1.size } }
    var totalPacked: Int64 { entries.reduce(0) { $0 + $1.packedSize } }
    var topLevelNames: [String] {
        var seen = Set<String>(); var out: [String] = []
        for entry in entries {
            guard let top = Self.topName(of: entry.name) else { continue }
            if seen.insert(top).inserted { out.append(top) }
        }
        return out
    }

    /// @witness HostileArchiveTests.testANameThatClimbsOutAsksNothing
    static func topName(of name: String) -> String? {
        name.split(separator: "/").lazy.map(String.init).first { $0 != "." && $0 != ".." }
    }
    var volumes = 1
}
