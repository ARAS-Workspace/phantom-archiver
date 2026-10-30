import Foundation

/// @witness PrompterTests
protocol Prompter {
    func ask(_ question: Question) -> Answer
    func report(_ report: Report)
    func askPassword(archiveName: String, wrong: Bool) -> String?
    func askOverwrite(existing: [String], dest: String) -> Dialogs.OverwriteMode
    func choose(_ panel: Panel) -> [URL]
    func openInBrowser(_ page: URL)
}
