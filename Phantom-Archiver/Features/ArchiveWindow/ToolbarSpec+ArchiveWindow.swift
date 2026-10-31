import AppKit

extension ToolbarSpec {
    /// @witness ArchiveWindowViewTests.testTheWindowComesUpAsDecided
    /// @witness ArchiveWindowCommandTests.testTheToolbarExtracts
    static let archiveWindow = ToolbarSpec(name: "ArchiveWindow", style: .unified, items: [
        .navigation(label: "toolbar_back_forward", steps: [
            Step(command: .goBack, symbol: "chevron.left", label: "go_back"),
            Step(command: .goForward, symbol: "chevron.right", label: "go_forward"),
        ]),
        .choice(label: "toolbar_view", steps: [
            Step(command: .viewAsList, symbol: "list.bullet", label: "view_as_list"),
            Step(command: .viewAsColumns, symbol: "rectangle.split.3x1", label: "view_as_columns"),
        ]),
        .menu(.extractTo, symbol: "arrow.down.circle", label: "extract", tip: "toolbar_extract_tooltip",
              items: [(.extractTo, "action_extract_to"), (.extractHere, "action_extract_here"),
                      (.extractToFolder, "action_extract_to_folder")]),
        .command(.testArchive, symbol: "checkmark.shield", label: "toolbar_test", tip: "toolbar_test_tooltip"),
        .command(.showInfo, symbol: "sidebar.right", label: "toolbar_info", tip: "toolbar_info_tooltip"),
        .command(.closeArchive, symbol: "xmark.circle", label: "action_close_archive", tip: "toolbar_close_tooltip"),
        .search(label: "search_label", placeholder: "search_placeholder"),
        .language,
    ])
}
