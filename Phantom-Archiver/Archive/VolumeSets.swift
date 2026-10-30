import Foundation

/// @witness VolumeSetsTests
/// @witness RARTests.testOldStyleVolumesChosenTogetherAreExtractedOnce
/// @witness RARTests.testLaterVolumesChosenAloneAreReadFromTheFirst
enum VolumeSets {
    static func firstVolumes(_ paths: [String]) -> [String] {
        var result: [String] = []
        var placed: [String: (index: Int, number: Int)] = [:]
        for path in paths {
            guard let volume = Volume(path) else { result.append(path); continue }
            let pick = FileManager.default.fileExists(atPath: volume.first)
                ? (path: volume.first, number: Int.min) : (path: path, number: volume.number)
            if let earlier = placed[volume.set] {
                if pick.number < earlier.number {
                    result[earlier.index] = pick.path
                    placed[volume.set] = (earlier.index, pick.number)
                }
            } else {
                placed[volume.set] = (result.count, pick.number)
                result.append(pick.path)
            }
        }
        return result
    }

    /// @witness VolumeSetsTests.testTheVolumesOfASetAmongNames
    static func members(of name: String, in names: [String]) -> [String] {
        guard let volume = Volume(name) else { return [name] }
        return names.compactMap { other in Volume(other).flatMap { $0.set == volume.set ? (other, $0.number) : nil } }
            .sorted { $0.1 < $1.1 }
            .map(\.0)
    }
}

private struct Volume {
    let set: String
    let number: Int
    let first: String

    init?(_ path: String) {
        let ns = path as NSString
        let ext = ns.pathExtension
        let stem = ns.deletingPathExtension
        let lowerExt = ext.lowercased()
        if lowerExt == "rar", let part = stem.range(of: #"\.part\d+$"#, options: [.regularExpression, .caseInsensitive]) {
            let digits = stem[part].dropFirst(".part".count)
            let base = String(stem[..<part.lowerBound])
            set = base.lowercased() + ".partN.rar"
            number = Int(digits) ?? 0
            first = base + stem[part].prefix(".part".count) + String(repeating: "0", count: digits.count - 1) + "1." + ext
        } else if lowerExt.range(of: #"^\d{3}$"#, options: .regularExpression) != nil,
                  ["7z", "zip", "rar", "tar", "bin"].contains((stem as NSString).pathExtension.lowercased()) {
            set = stem.lowercased() + ".NNN"
            number = Int(ext) ?? 0
            first = stem + ".001"
        } else if lowerExt.range(of: #"^[rz]\d\d$"#, options: .regularExpression) != nil {
            let head = lowerExt.hasPrefix("r") ? "rar" : "zip"
            set = stem.lowercased() + "." + head
            number = (Int(ext.dropFirst()) ?? 0) + 1
            first = stem + "." + head
        } else if lowerExt == "rar" || lowerExt == "zip" {
            set = stem.lowercased() + "." + lowerExt
            number = 0
            first = path
        } else {
            return nil
        }
    }
}
