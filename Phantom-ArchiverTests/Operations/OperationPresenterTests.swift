import XCTest
@testable import PhantomArchiver

/// The operations show nothing of their own: a presenter the app gives them at launch shows each one while it runs, in
/// the progress window after its delay and on the Dock, and takes both down once it has ended. Ops.runJob and runRar
/// built the window and drove the Dock themselves, so the Operations layer depended on the progress feature.
@MainActor
final class OperationPresenterTests: XCTestCase {
    func testTheAppPresentsItsOperationsWithTheProgressWindowAndTheDock() {
        XCTAssertTrue(Ops.presenter is ProgressPresenter, "\(String(describing: Ops.presenter))")
    }

    /// No code of the Operations layer names the progress window, the Dock's progress or a hosted window; its markers
    /// name their tests.
    func testTheOperationsNameNoWindow() throws {
        let folder = Repository.sources.appendingPathComponent("Operations")
        var found: [String] = []
        for name in try FileManager.default.contentsOfDirectory(atPath: folder.path) where name.hasSuffix(".swift") {
            let lines = try String(contentsOf: folder.appendingPathComponent(name), encoding: .utf8).components(separatedBy: "\n")
            for (index, line) in lines.enumerated()
            where !line.trimmingCharacters(in: .whitespaces).hasPrefix("//")
                && ["ProgressWindow", "DockProgress", "HostWindow"].contains(where: { line.contains($0) }) {
                found.append("\(name):\(index + 1)")
            }
        }
        XCTAssertEqual(found, [], "an operation presents itself")
    }
}
