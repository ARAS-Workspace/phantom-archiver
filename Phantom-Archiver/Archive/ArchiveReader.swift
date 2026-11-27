import Foundation

enum ArchiveReader {
    enum ListOutcome {
        case ok(ArchiveInfo)
        case wrongPassword
        case error(OperationResult)
    }

    /// @witness ArchiveReaderTests
    static func list(_ path: String, password: String?) -> ListOutcome {
        switch SevenZipBridge.list(path, password: password) {
        case .failure(let failure):
            if failure.code.isPasswordProblem { return .wrongPassword }
            return .error(OperationResult(code: 2, output: "ERROR: " + OperationResult.message(for: failure.code, failure.message),
                                    notArchive: failure.code == .notArchive))
        case .success(let listing):
            return .ok(info(from: listing, path: path))
        }
    }

    private static let modifiedFormat: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd HH:mm:ss"
        return f
    }()

    private static func info(from listing: SevenZipBridge.Listing, path: String) -> ArchiveInfo {
        let entries = listing.items.map { item -> ArchiveEntry in
            let name = item.path.hasSuffix("/") ? String(item.path.dropLast()) : item.path
            var entry = ArchiveEntry(name: name, isDirectory: item.isDirectory)
            entry.size = Int64(clamping: item.size)
            entry.packedSize = Int64(clamping: item.packedSize)
            if entry.size > 0, entry.packedSize > 0 { entry.ratio = "\(Int(Double(entry.packedSize) * 100 / Double(entry.size)))%" }
            entry.mtime = item.modified.map { modifiedFormat.string(from: $0) } ?? ""
            entry.crc = item.crc.map { String(format: "%08X", $0) } ?? ""
            entry.encrypted = item.encrypted
            return entry
        }

        let tarCompressed = !listing.container.isEmpty && listing.type.lowercased() == "tar"
        let formatName: String
        if tarCompressed {
            formatName = "tar + \(listing.container.lowercased())"
        } else {
            switch listing.type.lowercased() {
            case "rar5": formatName = "RAR 5"
            case "rar": formatName = "RAR 4"
            case "7z": formatName = "7z"
            default: formatName = listing.type.uppercased()
            }
        }

        var info = ArchiveInfo(path: path, formatName: formatName, entries: entries)
        info.headersEncrypted = listing.headersEncrypted
        info.solid = listing.solid
        info.volumes = max(1, Int(listing.volumes))
        return info
    }
}
