import AppKit

/// @witness MenuBarTests.testTheHelpMenuOpensTheReadmeInTheAppsLanguageAndTheChangelog
extension AppDelegate {
    @objc func openHelp(_ sender: Any?) { Dialogs.open(AppInfo.helpPage(.readme, language: loc.current)) }

    @objc func openReleaseNotes(_ sender: Any?) { Dialogs.open(AppInfo.helpPage(.changelog, language: loc.current)) }
}
