import XCTest
@testable import PhantomArchiver

/// Every @witness marker in the app's sources names a test class, or a test of one, that exists in this bundle. A
/// marker is a /// line that holds "@witness" and one name, <TestClass> or <TestClass>.<testMethod>; any other ///
/// line that holds "@witness" is one gone wrong. main.swift's legend writes its examples in // lines, which are not
/// markers.
final class WitnessTests: XCTestCase {
    /// What is wrong with the markers in `source`, each with `file` and its line: a name that is no test here, or a
    /// line that is not a marker's shape.
    static func problems(in source: String, file: String) -> [String] {
        var found: [String] = []
        for (index, line) in source.components(separatedBy: "\n").enumerated() {
            let text = line.trimmingCharacters(in: .whitespaces)
            guard text.hasPrefix("///"), text.contains("@witness") else { continue }
            let place = "\(file):\(index + 1)"
            let words = text.dropFirst(3).split(separator: " ")
            guard words.count == 2, words[0] == "@witness" else {
                found.append("\(place): not a marker: \(text)")
                continue
            }
            if let missing = missing(String(words[1])) { found.append("\(place): \(missing)") }
        }
        return found
    }

    /// Why `name`, <TestClass> or <TestClass>.<testMethod>, is no test in this bundle; nil when it is one. A test that
    /// throws answers to its name with "AndReturnError:" after it.
    static func missing(_ name: String) -> String? {
        let parts = name.split(separator: ".", omittingEmptySubsequences: false).map(String.init)
        guard (1...2).contains(parts.count), !parts.contains(where: \.isEmpty) else { return "not a test's name: \(name)" }
        guard let type = NSClassFromString("PhantomArchiverTests.\(parts[0])") as? XCTestCase.Type else {
            return "no test class \(parts[0])"
        }
        guard parts.count == 2 else { return nil }
        let method = parts[1]
        guard method.hasPrefix("test"),
              type.instancesRespond(to: Selector(method)) || type.instancesRespond(to: Selector(method + "AndReturnError:"))
        else { return "no test \(name)" }
        return nil
    }

    func testEveryMarkerNamesATest() throws {
        let files = try FileManager.default.subpathsOfDirectory(atPath: Repository.sources.path).filter { $0.hasSuffix(".swift") }
        XCTAssertFalse(files.isEmpty, "no source was read")
        let problems = try files.sorted().flatMap { file in
            Self.problems(in: try String(contentsOf: Repository.sources.appendingPathComponent(file), encoding: .utf8), file: file)
        }
        XCTAssertEqual(problems, [])
    }

    /// A class or a test that does not exist, and a /// line that is not a marker's shape, are each found with their
    /// line; a class, a test and a test that throws that exist are not, and neither is a // line.
    func testAMarkerNamingNoTestIsFound() {
        let source = """
            /// @witness WitnessTests
            /// @witness WitnessTests.testAMarkerNamingNoTestIsFound
            /// @witness WitnessTests.testEveryMarkerNamesATest
            /// @witness NoSuchTests
            /// @witness WitnessTests.testNothing
            /// @witness Repository
            /// @witness
            /// @witness WitnessTests trailing
            //   /// @witness NoSuchTests
            """
        XCTAssertEqual(Self.problems(in: source, file: "f.swift"), [
            "f.swift:4: no test class NoSuchTests",
            "f.swift:5: no test WitnessTests.testNothing",
            "f.swift:6: no test class Repository",
            "f.swift:7: not a marker: /// @witness",
            "f.swift:8: not a marker: /// @witness WitnessTests trailing",
        ])
    }
}
