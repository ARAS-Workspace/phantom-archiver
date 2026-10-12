import XCTest
@testable import MacRAR

/// The debug variables answer every question the app asks before it comes up, so the tests and the copies of the app
/// they start never wait at an alert: MACRAR_DEBUG_CONFIRM prints a report, a page and a question instead, answering
/// a confirmation yes unprinted, a question with its first button and the file associations Not Now, and prints a
/// panel's title, answered with MACRAR_DEBUG_CHOOSE's path or cancelled; MACRAR_DEBUG_PASSWORD,
/// MACRAR_DEBUG_PASSWORD_RETRY and MACRAR_DEBUG_OVERWRITE answer their questions with or without it. The update alert's
/// answers are in LaunchQuestionsTests and UpdateCheckerTests.
final class DebugAnswersTests: XCTestCase {
    override func setUp() {
        setDebugAnswers()
    }

    override func tearDown() {
        clearDebugAnswers()
    }

    func testAConfirmationIsAnsweredYesUnprinted() {
        let output = printed {
            XCTAssertTrue(Dialogs.confirm("Delete 2 items?", "a.txt, b.txt", okTitle: loc.t("delete"), destructive: true))
            XCTAssertTrue(Dialogs.confirm("Extract?", "to Desktop"))
        }
        XCTAssertEqual(output, "")
    }

    /// An error prints its title and detail as given, without the tool's output it carries for the alert to copy, and
    /// an empty detail stays empty.
    func testAReportPrintsItsTitleAndDetail() {
        XCTAssertEqual(printed { Dialogs.error("Extraction failed", "CRC failed in a.txt", details: "full\noutput") },
                       "Extraction failed: CRC failed in a.txt\n")
        XCTAssertEqual(printed { Dialogs.error("Extraction failed", "") }, "Extraction failed: \n")
        XCTAssertEqual(printed { Dialogs.info("Test passed", "x.zip is intact") }, "Test passed: x.zip is intact\n")
    }

    func testAPageIsPrintedInsteadOfOpened() throws {
        let page = try XCTUnwrap(URL(string: "https://www.rarlab.com/download.htm"))
        XCTAssertEqual(printed { Dialogs.openInBrowser(page) }, "open https://www.rarlab.com/download.htm\n")
    }

    /// The first question and the one after a wrong password each take their own variable, printing nothing; an empty
    /// answer is a password too.
    func testThePasswordQuestionsTakeTheirVariables() {
        withEnvironment(["MACRAR_DEBUG_PASSWORD": "şifre 1", "MACRAR_DEBUG_PASSWORD_RETRY": "şifre 2"]) {
            let output = printed {
                XCTAssertEqual(Dialogs.askPassword(archiveName: "x.7z"), "şifre 1")
                XCTAssertEqual(Dialogs.askPassword(archiveName: "x.7z", wrong: true), "şifre 2")
            }
            XCTAssertEqual(output, "")
        }
        withEnvironment(["MACRAR_DEBUG_PASSWORD": "", "MACRAR_DEBUG_PASSWORD_RETRY": "__cancel__"]) {
            XCTAssertEqual(Dialogs.askPassword(archiveName: "x.7z"), "")
            XCTAssertNil(Dialogs.askPassword(archiveName: "x.7z", wrong: true))
        }
    }

    func testTheOverwriteQuestionTakesItsVariable() {
        let answers: [String: Dialogs.OverwriteMode] = ["overwrite": .overwrite, "rename": .rename, "skip": .skip, "cancel": .cancel]
        for (value, mode) in answers {
            withEnvironment(["MACRAR_DEBUG_OVERWRITE": value]) {
                XCTAssertEqual(Dialogs.askOverwrite(existing: ["a.txt"], dest: "/tmp/out"), mode, value)
            }
        }
    }

    /// The file associations question prints and is answered Not Now, leaving the user's associations as they are.
    func testTheAssociationsQuestionIsAnsweredNotNow() {
        let title = loc.t("assoc_title", AppInfo.name)
        let message = loc.t("assoc_message_first_launch") + "\n\n" + loc.t("assoc_confirm_note")
        XCTAssertEqual(printed { XCTAssertFalse(Associations.show(firstLaunch: true)) }, "\(title): \(message)\n")
    }

    /// A downloaded copy's placement warning prints, answered OK with "Don't show this again" left unticked.
    func testThePlacementWarningPrintsAndStaysOn() throws {
        let key = QuickActions.placementWarningOffKey
        let saved = UserDefaults.standard.object(forKey: key)
        defer { UserDefaults.standard.set(saved, forKey: key) }
        UserDefaults.standard.removeObject(forKey: key)
        let title = loc.t("quick_actions_need_applications_title", AppInfo.name)
        let message = loc.t("quick_actions_need_applications_message", AppInfo.name, AppInfo.name)
        let delegate = try XCTUnwrap(AppDelegate.shared)
        withEnvironment(["MACRAR_DEBUG_PLACEMENT": "downloaded"]) {
            XCTAssertEqual(printed { delegate.warnAboutPlacementWhenIdle() }, "\(title): \(message)\n")
        }
        XCTAssertFalse(UserDefaults.standard.bool(forKey: key))
    }

    /// Without RARLAB's rar, the question that walks the user through getting it should print and be answered like the
    /// others. It reaches the screen instead, with nothing printed; the screen cancels it, so neither the download page
    /// nor a panel opens here.
    func testTheRarToolQuestionsTakeTheDebugAnswersIsAKnownIssue() {
        var reached: [UnseenScreen.Prompt] = []
        let output = printed { reached = reachingTheScreen { XCTAssertFalse(RarTools.askForTool()) } }
        XCTExpectFailure("the RAR tool's questions come up even with MACRAR_DEBUG_CONFIRM") {
            XCTAssertEqual(reached, [])
            XCTAssertEqual(output, "\(loc.t("rar_tool_required_title")): \(loc.t("rar_tool_required_message"))\n")
        }
    }

    /// The open and save panels print their titles and are cancelled: Extract To's folder, Open's and Add Files' files,
    /// and Create Archive's Browse. They used to come up.
    func testThePanelsTakeTheDebugAnswers() {
        var reached: [UnseenScreen.Prompt] = []
        let output = printed {
            reached = reachingTheScreen {
                XCTAssertNil(Dialogs.chooseFolder(title: "Extract to", prompt: "Extract"))
                XCTAssertEqual(Dialogs.chooseFiles(title: "Open", prompt: "Open", archivesOnly: true), [])
                XCTAssertEqual(Dialogs.choose(Panel(kind: .save, title: "Save", name: "x.zip")), [])
            }
        }
        XCTAssertEqual(reached, [])
        XCTAssertEqual(output, "choose Extract to\nchoose Open\nchoose Save\n")
    }

    /// MACRAR_DEBUG_CHOOSE answers a panel with the path it gives, a folder or a file alike.
    func testAPanelTakesThePathItIsGiven() {
        withEnvironment(["MACRAR_DEBUG_CHOOSE": "/tmp/çıktı"]) {
            let output = printed {
                XCTAssertEqual(Dialogs.chooseFolder(title: "Extract to", prompt: "Extract"), "/tmp/çıktı")
                XCTAssertEqual(Dialogs.chooseFiles(title: "Add", prompt: "Add", archivesOnly: false), ["/tmp/çıktı"])
            }
            XCTAssertEqual(output, "choose Extract to\nchoose Add\n")
        }
    }
}
