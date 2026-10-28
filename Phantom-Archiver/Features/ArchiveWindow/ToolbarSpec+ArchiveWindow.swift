import AppKit

extension ToolbarSpec {
    /// The archive window's toolbar, beside its title: the app's icon before the title, which fills the title's place
    /// in a window with nothing open, then Extract, whose menu offers the three ways, Add, Delete, Test,
    /// Info, which opens and closes the info panel, Close Archive, which leaves the window (Close, ⌘W, closes it), and
    /// the search field.
    static let archiveWindow = ToolbarSpec(name: "ArchiveWindow", style: .unified, items: [
        .appIcon,
        .menu(.extractTo, symbol: "arrow.down.circle", label: "extract", tip: "toolbar_extract_tooltip",
              items: [(.extractTo, "action_extract_to"), (.extractHere, "action_extract_here"),
                      (.extractToFolder, "action_extract_to_folder")]),
        .command(.addFiles, symbol: "plus", label: "add", tip: "toolbar_add_tooltip"),
        .command(.deleteSelected, symbol: "trash", label: "delete", tip: "toolbar_delete_tooltip"),
        .command(.testArchive, symbol: "checkmark.shield", label: "toolbar_test", tip: "toolbar_test_tooltip"),
        .command(.showInfo, symbol: "sidebar.right", label: "toolbar_info", tip: "toolbar_info_tooltip"),
        .command(.closeArchive, symbol: "xmark.circle", label: "action_close_archive", tip: "toolbar_close_tooltip"),
        .search(label: "search_label", placeholder: "search_placeholder"),
    ])
}
