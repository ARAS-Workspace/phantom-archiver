import AppKit

/// @witness PrompterTests
protocol Prompter {
    func ask(_ question: Question) -> Answer
    func report(_ report: Report)
    func askPassword(archiveName: String, wrong: Bool) -> String?
    func askOverwrite(existing: [String], dest: String) -> Dialogs.OverwriteMode
    func choose(_ panel: Panel) -> [URL]
    func open(_ url: URL)
    func createArchive(_ form: CompressFormModel, on host: NSWindow?, completion: @escaping (CompressOptions?) -> Void)
}
