import XCTest
@testable import PhantomArchiver

/// The screen as the tests see it: a question, report, panel or page that gets this far is recorded and cancelled,
/// never shown.
final class UnseenScreen: Prompter {
    enum Prompt {
        case ask(Question)
        case report(Report)
        case password(archiveName: String, wrong: Bool)
        case overwrite(existing: [String], dest: String)
        case choose(Panel)
        case open(URL)
        case createArchive(path: String)
    }

    private(set) var reached: [Prompt] = []

    /// The button that changes nothing: Later for the update alert, which would otherwise skip the version, and the
    /// last one elsewhere (Cancel, Not Now, or OK alone).
    func ask(_ question: Question) -> Answer {
        reached.append(.ask(question))
        return Answer(button: question.topic == .update ? 1 : max(question.buttons.count - 1, 0))
    }

    func report(_ report: Report) { reached.append(.report(report)) }

    func askPassword(archiveName: String, wrong: Bool) -> String? {
        reached.append(.password(archiveName: archiveName, wrong: wrong))
        return nil
    }

    func askOverwrite(existing: [String], dest: String) -> Dialogs.OverwriteMode {
        reached.append(.overwrite(existing: existing, dest: dest))
        return .cancel
    }

    func choose(_ panel: Panel) -> [URL] {
        reached.append(.choose(panel))
        return []
    }

    func open(_ url: URL) { reached.append(.open(url)) }

    func createArchive(_ form: CompressFormModel, on host: NSWindow?, completion: @escaping (CompressOptions?) -> Void) {
        reached.append(.createArchive(path: MainActor.assumeIsolated { form.path }))
        completion(nil)
    }
}

extension XCTestCase {
    /// Runs `body` with `prompter` asking the app's questions, then puts back the one that did.
    func withPrompter(_ prompter: any Prompter, _ body: () throws -> Void) rethrows {
        let earlier = Dialogs.prompter
        Dialogs.prompter = prompter
        defer { Dialogs.prompter = earlier }
        try body()
    }

    /// What reaches the screen while `body` runs, past the debug answers: an unseen screen stands in for the alerts and
    /// panels, so that a question no variable answers fails the test instead of coming up.
    func reachingTheScreen(_ body: () throws -> Void) rethrows -> [UnseenScreen.Prompt] {
        let screen = UnseenScreen()
        try withPrompter(DebugPrompter(base: screen), body)
        return screen.reached
    }
}

/// A Create Archive form for a ZIP at `path`, reading its last choices from a suite of the tests' own, which it never
/// writes, rather than from the user's settings.
@MainActor
func createArchiveForm(_ path: String) -> CompressFormModel {
    var options = CompressOptions(archivePath: path)
    options.format = .zip
    let store = PrefsStore(defaults: UserDefaults(suiteName: "Phantom-ArchiverTests-Prompting") ?? .standard)
    return CompressFormModel(options: options, itemCount: 1, store: store)
}

/// Two prompts are the same when they say the same: a question by its topic and every text it reads in the app's
/// language now.
extension UnseenScreen.Prompt: Equatable {
    static func == (lhs: Self, rhs: Self) -> Bool {
        switch (lhs, rhs) {
        case let (.ask(one), .ask(other)): return one.topic == other.topic && said(one) == said(other)
        case let (.report(one), .report(other)): return one == other
        case let (.password(name, wrong), .password(otherName, otherWrong)): return name == otherName && wrong == otherWrong
        case let (.overwrite(existing, dest), .overwrite(otherExisting, otherDest)): return existing == otherExisting && dest == otherDest
        case let (.choose(one), .choose(other)): return one == other
        case let (.open(one), .open(other)): return one == other
        case let (.createArchive(one), .createArchive(other)): return one == other
        default: return false
        }
    }

    private static func said(_ question: Question) -> [String] {
        [question.title, question.message].map { $0.read(loc) } + question.buttons.map { $0.read(loc) }
            + [question.suppression?.read(loc) ?? "-"]
            + question.choices.flatMap { [$0.title.read(loc), $0.detail.read(loc), "\($0.warns)", "\($0.isOn)"] }
    }
}
