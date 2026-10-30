// Phantom-Archiver — application entry point.
//
// ─── HOW TO READ THIS CODEBASE ────────────────────────────────────────
//
// Production sources carry no prose. Comments here do not explain, argue
// or restate what the code does: the code is the only authority on its
// own behaviour. What a comment may carry is a pointer to where a claim
// about it is proven.
//
//   /// @witness <TestClass>
//   /// @witness <TestClass>.<testMethod>
//       An XCTest class or test in Phantom-ArchiverTests drives this symbol
//       and asserts on it. Grep the name to read the assertions; the test
//       class's own comments say what it covers. A symbol with several
//       markers is exercised from several sides. WitnessTests fails when a
//       marker names a class or test that does not exist.
//
//   // MARK: -
//       Navigation only, never where a behavioural guarantee is recorded.
//
//   SwiftLint directives
//       Read by the linter, never by a reader.
//
// The markers are not exhaustive: an unmarked symbol is "not annotated",
// never "not tested", and never wrong or unimportant.
//
// The tests are documented differently: each test class says what it
// covers, and each test what it shows. Read those before the bodies.
//
// ──────────────────────────────────────────────────────────────────────

import AppKit

let app = NSApplication.shared
let delegate = AppDelegate()
AppDelegate.shared = delegate
app.delegate = delegate

// Before anything is opened: ZIP names stored in a Windows code page are read as Windows reads them in the user's region
SevenZipBridge.windowsCodePages = WindowsCodePages(.current)

let launch = LaunchArguments(Array(CommandLine.arguments.dropFirst()))
delegate.pendingCommand = launch.command
delegate.pendingFiles = launch.files

app.run()
