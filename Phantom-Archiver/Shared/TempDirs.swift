import Foundation

/// @witness TempDirsTests
enum TempDirs {
    enum Kind: String, CaseIterable {
        case archiver = "Archiver", quickLook = "ql", drag, open, password, rarInstall = "rar-install"
    }

    private static var created: [String] = []
    private static let lock = NSLock()

    static func make(_ kind: Kind = .archiver) -> String {
        let name = "\(kind.rawValue)-\(getpid())-\(UUID().uuidString)"
        let path = FileManager.default.temporaryDirectory.appendingPathComponent(name).path
        lock.lock(); created.append(path); lock.unlock()
        return path
    }

    static func cleanupAll() {
        lock.lock(); let list = created; created = []; lock.unlock()
        for path in list { try? FileManager.default.removeItem(atPath: path) }
    }

    /// @witness TempDirsTests.testTheCopiesOfEndedProcessesAreSwept
    /// @witness TempDirsTests.testALaunchSweepsTheFolderItIsGiven
    static func sweep(in folder: String, isRunning: (pid_t) -> Bool = TempDirs.isRunning) {
        let fm = FileManager.default
        for name in (try? fm.contentsOfDirectory(atPath: folder)) ?? [] {
            guard let owner = owner(of: name), owner != getpid(), !isRunning(owner) else { continue }
            try? fm.removeItem(atPath: (folder as NSString).appendingPathComponent(name))
        }
    }

    /// @witness TempDirsTests.testACopysNameCarriesItsProcess
    static func owner(of name: String) -> pid_t? {
        for kind in Kind.allCases where name.hasPrefix(kind.rawValue + "-") {
            let rest = name.dropFirst(kind.rawValue.count + 1)
            guard let dash = rest.firstIndex(of: "-"), let pid = pid_t(rest[..<dash]),
                  UUID(uuidString: String(rest[rest.index(after: dash)...])) != nil else { continue }
            return pid
        }
        return nil
    }

    static func isRunning(_ pid: pid_t) -> Bool { kill(pid, 0) == 0 || errno == EPERM }
}
