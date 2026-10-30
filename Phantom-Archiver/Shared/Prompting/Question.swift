import Foundation

/// @witness PrompterTests.testTheRarToolQuestionIsAValue
/// @witness PrompterTests.testTheAssociationsQuestionListsTheGroups
struct Question: Equatable {
    enum Topic: Equatable {
        case question
        case confirmation
        case associations
        case update
        case rarToolMissing
        case rarToolDownloading
    }

    struct Choice: Equatable {
        let title: String
        let detail: String
        let warns: Bool
        let isOn: Bool
    }

    var topic: Topic
    var title = ""
    var message = ""
    var buttons: [String] = []
    var suppression: String?
    var choices: [Choice] = []
}

struct Answer: Equatable {
    var button: Int
    var suppressed = false
    var chosen: [Int] = []
}
