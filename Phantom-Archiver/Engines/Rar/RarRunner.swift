import Foundation

enum RarRunner {
    /// @witness PasswordTests.testRarGetsThePasswordByteForByteAndNeverInItsArguments
    /// @witness PasswordTests.testLargeArchivesKeepThePasswordOutOfSightAndComeBackWhole
    static func passwordSwitch(_ pw: String?, encryptHeaders: Bool = false) -> [String] {
        guard let pw, !pw.isEmpty else { return [] }
        return [encryptHeaders ? "-hp" : "-p"]
    }

    /// @witness RARTests.testCompressTakesExactlyTheChosenItems
    /// @witness RarConfigurationTests.testCreateArchiveTakesNoSwitchOfTheUsersOwn
    static let addArguments = ["a", "-cfg-", "-ep1", "-y"]

    static func makeProcess(_ args: [String], cwd: String?) -> Process {
        let process = Process()
        process.executableURL = RarTools.rarURL ?? URL(fileURLWithPath: "/nonexistent/rar")
        process.arguments = args
        var env = ProcessInfo.processInfo.environment
        env["LANG"] = "en_US.UTF-8"
        env["LC_ALL"] = "en_US.UTF-8"
        process.environment = env
        if let cwd { process.currentDirectoryURL = URL(fileURLWithPath: cwd) }
        process.standardInput = FileHandle.nullDevice
        return process
    }
}
