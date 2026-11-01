import XCTest
@testable import PhantomArchiver

/// The debug variables' names are written in DebugVariable alone, but the scheme in project.yml sets its variables by
/// name: each name it sets is one of DebugVariable's, or an action would set a variable the app never reads.
final class DebugVariableTests: XCTestCase {
    func testTheSchemeSetsOnlyTheAppsVariables() throws {
        let project = try String(contentsOf: Repository.root.appendingPathComponent("project.yml"), encoding: .utf8)
        let names = NSRegularExpression(literal: "PHANTOM_ARCHIVER_[A-Z_]+")
            .matches(in: project, range: NSRange(project.startIndex..., in: project))
            .compactMap { Range($0.range, in: project).map { String(project[$0]) } }
        XCTAssertEqual(Set(names), [DebugVariable.noUpdateCheck.name, DebugVariable.unseen.name])
    }

    /// Each variable has a name of its own, and every name starts as the Release check looks for: the names are no
    /// longer raw values, which the compiler kept apart, and only a Debug build carries them.
    func testEachVariableHasANameOfItsOwn() {
        let names = DebugVariable.allCases.map(\.name)
        XCTAssertEqual(Set(names).count, names.count, "\(names)")
        for name in names { XCTAssertTrue(name.hasPrefix("PHANTOM_ARCHIVER_"), name) }
    }
}
