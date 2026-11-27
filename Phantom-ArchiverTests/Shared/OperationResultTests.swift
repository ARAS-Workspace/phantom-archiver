import XCTest
@testable import PhantomArchiver

/// The library's outcomes in the shape the operations branch on.
final class OperationResultTests: XCTestCase {
    private func result(_ code: SevenZipBridge.Code, error: String = "", messages: [String] = []) -> OperationResult {
        OperationResult(SevenZipBridge.Outcome(code: code, error: error, messages: messages))
    }

    func testSuccessAndWarnings() {
        XCTAssertTrue(result(.ok).ok)
        XCTAssertEqual(result(.ok).code, 0)
        let warning = result(.warning, messages: ["WARNING: Permission denied : /src/locked"])
        XCTAssertTrue(warning.ok)
        XCTAssertEqual(warning.code, 1)
        XCTAssertTrue(warning.errorSummary.contains("denied"))
    }

    func testPasswordProblemsAskAgain() {
        for code in [SevenZipBridge.Code.passwordRequired, .wrongPassword] {
            let mapped = result(code, error: "Wrong password")
            XCTAssertFalse(mapped.ok)
            XCTAssertTrue(mapped.wrongPassword, "\(code)")
        }
        XCTAssertFalse(result(.dataError, error: "CRC Failed : a.txt").wrongPassword)
    }

    /// A password problem and an archive 7-Zip cannot open are its codes alone: its lines name the files, and a file can
    /// be named with the words of either.
    func testTheFlagsAreTheCodesNotTheWords() {
        let named = result(.dataError, error: "CRC Failed : Wrong password.txt",
                           messages: ["ERROR: CRC Failed : Wrong password.txt", "ERROR: Data Error : Cannot open encrypted archive.bin"])
        XCTAssertFalse(named.wrongPassword, named.output)
        XCTAssertFalse(result(.failed, error: "Cannot open the file as archive.zip").notArchive)
        XCTAssertTrue(result(.notArchive).notArchive)
    }

    func testFailuresCarryTheirMessage() {
        let failed = result(.dataError, error: "Data Error : sub/b.bin", messages: ["ERROR: Data Error : sub/b.bin"])
        XCTAssertFalse(failed.ok)
        XCTAssertEqual(failed.output, "ERROR: Data Error : sub/b.bin")
        let unlisted = result(.failed, error: "Disk full")
        XCTAssertTrue(unlisted.output.contains("Disk full"))
        XCTAssertTrue(result(.notArchive, error: "Cannot open the file as archive").notArchive)
        XCTAssertTrue(result(.cancelled).cancelled)
    }

    /// rar's banner, trial and evaluation lines are left out of what is told, also when no line names an error and the
    /// last lines are told instead (the lines rar 7.23 prints before it adds anything).
    func testRarsBannerIsLeftOutOfTheSummary() {
        let output = "\nRAR 7.23   Copyright (c) 1993-2026 Alexander Roshal   27 Jun 2026\n"
            + "Trial version             Type 'rar -?' for help\n\nEvaluation copy. Please register.\n\n"
            + "Creating archive out.rar\n\nAdding    a.txt   OK \nDone"
        XCTAssertEqual(OperationResult(code: 2, output: output).errorSummary, "Creating archive out.rar\nAdding    a.txt   OK\nDone")
    }

    /// A compressed tar that would unpack past the free space is said in the app's words, not the library's.
    func testACompressedTarPastTheFreeSpaceIsSaidInTheAppsWords() {
        let full = result(SevenZipBridge.Code(SEVENZIP_ERR_NO_SPACE),
                          error: "The compressed tar would unpack to more than the space allowed for it")
        XCTAssertFalse(full.ok)
        XCTAssertTrue(full.errorSummary.contains(loc.t("compressed_tar_no_space")), full.errorSummary)
        XCTAssertFalse(full.errorSummary.contains("space allowed"), full.errorSummary)
    }
}
