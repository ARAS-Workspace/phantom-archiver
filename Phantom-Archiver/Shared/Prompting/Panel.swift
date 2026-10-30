import Foundation

/// @witness PrompterTests.testThePanelsAreValues
struct Panel: Equatable {
    enum Kind: Equatable { case open, save }
    var kind = Kind.open
    var title = ""
    var message: String?
    var prompt: String?
    var files = true
    var folders = false
    var createFolders = false
    var multiple = false
    var archivesOnly = false
    var directory: URL?
    var name: String?
}
