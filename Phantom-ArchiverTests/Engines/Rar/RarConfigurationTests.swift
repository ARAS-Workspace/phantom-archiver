import XCTest
@testable import PhantomArchiver

/// rar takes switches of the user's own from a configuration file (~/.rarrc, or .rarrc in $XDG_CONFIG_HOME/rar) and
/// from RARINISWITCHES unless it is given -cfg-. Every call the app makes to rar leaves them out: Create Archive makes
/// what its form chose, and the tool's version is read whatever they say. A configuration saying -df had rar delete
/// the sources for good once they were archived, and one saying -inul left the version blank, so that a tool that ran
/// was refused and the one installed counted as missing.
final class RarConfigurationTests: XCTestCase {
    private var rar: RarTool!
    private var workspace: Workspace!
    private var savedArguments: [String: Any]?

    override func setUpWithError() throws {
        rar = try RarTool.locate()
        workspace = try Workspace()
        let defaults = UserDefaults.standard
        let arguments = defaults.volatileDomain(forName: UserDefaults.argumentDomain)
        savedArguments = arguments
        defaults.removeVolatileDomain(forName: UserDefaults.argumentDomain)
        defaults.setVolatileDomain(arguments.merging(["RarPath": rar.url.path]) { $1 }, forName: UserDefaults.argumentDomain)
        setDebugAnswers()
    }

    override func tearDown() {
        if let savedArguments {
            clearDebugAnswers()
            UserDefaults.standard.removeVolatileDomain(forName: UserDefaults.argumentDomain)
            UserDefaults.standard.setVolatileDomain(savedArguments, forName: UserDefaults.argumentDomain)
        }
        savedArguments = nil
        workspace = nil
    }

    /// Runs `body` with a configuration file in the workspace and RARINISWITCHES both saying `switches`, then puts back
    /// the variables as they were.
    private func withUsersSwitches(_ switches: String, _ body: () throws -> Void) throws {
        let config = try workspace.makeDirectory("config/rar")
        try Data("switches=\(switches)\n".utf8).write(to: URL(fileURLWithPath: config).appendingPathComponent(".rarrc"))
        let variables = ["XDG_CONFIG_HOME": workspace.path("config"), "RARINISWITCHES": switches]
        let earlier = variables.map { ($0.key, getenv($0.key).map { String(cString: $0) }) }
        for (name, value) in variables { setenv(name, value, 1) }
        defer {
            for (name, value) in earlier {
                if let value { setenv(name, value, 1) } else { unsetenv(name) }
            }
        }
        try body()
    }

    func testCreateArchiveTakesNoSwitchOfTheUsersOwn() throws {
        var options = CompressOptions(archivePath: workspace.path("made.rar"))
        options.format = .rar5
        try withUsersSwitches("-df") {
            let made = compress([workspace.path("src/a.txt")], options)
            XCTAssertTrue(made.ok)
        }
        XCTAssertTrue(workspace.exists("src/a.txt"), "rar deleted the source")
        guard case .ok(let info) = ArchiveReader.list(workspace.path("made.rar"), password: nil) else {
            return XCTFail("the archive did not list")
        }
        XCTAssertEqual(info.entries.map(\.name), ["a.txt"])
    }

    /// The app's own seam is RarTools: the tool RarPath names is there, with its state and version. Asking for a tool
    /// that is there and removing one are not tried: the first answers yes whatever it does, the second would remove the
    /// tool installed for the user.
    func testTheAppsSeamIsRarTools() {
        XCTAssertTrue(RarToolService.installed.available())
        XCTAssertEqual(RarToolService.installed.state(), RarTools.tool)
        XCTAssertNotEqual(RarToolService.installed.state(), .missing)
    }

    func testTheToolsVersionIsReadWhateverTheUsersSwitches() throws {
        try withUsersSwitches("-inul") {
            guard case .version(let number) = RarTools.versionAnswer(of: rar.url) else {
                return XCTFail("\(RarTools.versionAnswer(of: rar.url))")
            }
            XCTAssertEqual(RarTools.version, "RAR \(number)", "Settings names the tool as rar's banner does")
        }
    }
}
