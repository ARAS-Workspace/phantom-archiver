import AppKit

extension Ops {
    static func decomposedForm(of password: String?) -> String? {
        guard let password else { return nil }
        let decomposed = password.decomposedStringWithCanonicalMapping
        return decomposed.unicodeScalars.elementsEqual(password.unicodeScalars) ? nil : decomposed
    }

    /// @witness PasswordTests.testArchivesLockedTheEarlierWayOpenWithThePasswordAsTyped
    /// @witness RARTests.testAnArchiveLockedTheEarlierWayOpensWithThePasswordAsTyped
    /// @witness ExtractOperationTests.testAWrongPasswordIsAskedAgain
    static func password(after password: String?, archive: String) -> String? {
        decomposedForm(of: password) ?? Dialogs.askPassword(archiveName: (archive as NSString).lastPathComponent, wrong: true)
    }

    static func zipTakes(password: String?) -> Bool {
        password?.unicodeScalars.allSatisfy { (0x20..<0x80).contains($0.value) } ?? true
    }

    /// @witness PasswordTests.testPasswordsAFormatCannotTakeAreExplained
    /// @witness PasswordTests.testLongPasswordsLockAsFarAsTheFormatGoes
    /// @witness CommandLineModeTests.testAZipPasswordBeyondAsciiIsExplained
    static func passwordProblem(_ password: String?, format: ArchiveFormat) -> String? {
        guard let password, !password.isEmpty else { return nil }
        switch format {
        case .zip:
            if !zipTakes(password: password) { return loc.t("zip_password_not_ascii") }
            if password.unicodeScalars.count > 99 { return loc.t("zip_password_too_long") }
        case .rar5:
            let used = String(String.UnicodeScalarView(password.unicodeScalars.prefix(127)))
            if used.utf16.count > 127 { return loc.t("rar_password_emoji_counted_twice") }
        case .sevenZip, .tar, .tgz, .txz, .tbz2:
            break
        }
        return nil
    }

    /// @witness PasswordTests.testARefusedPasswordLeavesNothingBehind
    /// @witness PasswordTests.testARefusedPasswordKeepsTheFileItWouldReplace
    static func findPassword(_ password: String, of info: ArchiveInfo, host: NSWindow?, completion: @escaping (String?) -> Void) {
        guard let sample = info.entries.filter({ $0.encrypted && !$0.isDirectory }).min(by: { $0.size < $1.size }) else {
            completion(password); return
        }
        let scratch = TempDirs.make("password")
        let operation = SevenZipBridge.Operation.extract(archive: info.path, destination: scratch, items: [sample.name],
                                                         overwrite: .overwrite, password: password)
        runJob(OperationProgress(action: "progress_checking_password", archive: info.path), operation: operation, host: host) { result in
            try? FileManager.default.removeItem(atPath: scratch)
            if result.cancelled { completion(nil); return }
            guard result.wrongPassword else { completion(password); return }
            guard let next = Ops.password(after: password, archive: info.path) else { completion(nil); return }
            findPassword(next, of: info, host: host, completion: completion)
        }
    }
}
