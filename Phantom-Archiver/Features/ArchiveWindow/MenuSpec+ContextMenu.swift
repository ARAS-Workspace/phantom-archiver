import AppKit

extension MenuSpec {
    /// @witness MenuBarTests.testTheArchiveWindowsContextMenuInBothLanguages
    /// @witness MenuSpecTests.testTheArchiveWindowsContextMenuInEnglishAndTurkish
    /// @witness ArchiveWindowCommandTests.testTheContextMenuExtractsTheSelection
    static func archiveContextMenu(loc: LocalizationManager) -> [Item] {
        [
            command(.openSelected, loc.t("open")),
            command(.quickLook, loc.t("action_quick_look")),
            .separator,
            command(.extractSelectedHere, loc.t("action_extract_selected_here")),
            command(.extractSelectedTo, loc.t("action_extract_selected_to")),
        ]
    }
}
