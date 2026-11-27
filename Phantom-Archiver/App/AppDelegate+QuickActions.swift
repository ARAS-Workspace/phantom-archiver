import AppKit

extension AppDelegate {
    /// @witness PlacementTests.testADownloadedCopySaysWhyAtLaunch
    func warnAboutPlacementWhenIdle() {
        guard QuickActions.placement == .downloaded,
              !Prefs.defaults.bool(forKey: QuickActions.placementWarningOffKey) else { return }
        Dialogs.whenIdle {
            if Dialogs.ask(QuickActions.placementQuestion).suppressed {
                Prefs.defaults.set(true, forKey: QuickActions.placementWarningOffKey)
            }
        }
    }

    /// @witness PlacementTests.testACopyOutsideApplicationsInstallsNoQuickActionsFromTheMenu
    /// @witness QuickActionsTests.testInstallWritesAWorkflowPerAction
    func installQuickActions(in directory: String = QuickActions.servicesDir, registerWithFinder: Bool = true) {
        guard QuickActions.ownedByThisCopy else {
            Dialogs.info(loc.t("quick_actions_need_applications_title", AppInfo.name),
                         loc.t("quick_actions_need_applications_message", AppInfo.name, AppInfo.name))
            return
        }
        let count = QuickActions.installAll(in: directory, registerWithFinder: registerWithFinder)
        Dialogs.info(loc.t("quick_actions_installed_title"), loc.t("quick_actions_installed_message", count))
    }
}
