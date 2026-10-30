import Foundation

extension QuickActions {
    enum Placement: Equatable {
        case applications
        case downloaded
        case elsewhere
    }

    static func placement(bundlePath: String, home: String) -> Placement {
        let path = (bundlePath as NSString).standardizingPath
        if path.hasPrefix("/Applications/") || path.hasPrefix(home + "/Applications/") { return .applications }
        if path.hasPrefix("/Volumes/") || path.contains("/AppTranslocation/")
            || path.hasPrefix(home + "/Downloads/") || path.hasPrefix(home + "/Desktop/") {
            return .downloaded
        }
        return .elsewhere
    }

    /// @witness PlacementTests.testWhereTheCopyRunsFrom
    static var placement: Placement {
        switch DebugVariable.placement.value() {
        case "downloaded": return .downloaded
        case "elsewhere": return .elsewhere
        default: return placement(bundlePath: Bundle.main.bundlePath, home: AppInfo.realHome)
        }
    }

    /// @witness QuickActionsTests.testTheTestHostDoesNotOwnTheQuickActions
    /// @witness PlacementTests.testACopyOutsideApplicationsInstallsNoQuickActionsFromTheMenu
    static var ownedByThisCopy: Bool { placement == .applications }

    static let placementWarningOffKey = "QuickActionsPlacementWarningOff"
}
