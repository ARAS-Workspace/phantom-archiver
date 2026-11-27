import Foundation

/// @witness PrompterTests.testTheRarToolQuestionIsAValue
/// @witness PrompterTests.testTheAssociationsQuestionListsTheGroups
struct Question {
    enum Topic: Equatable {
        case question
        case confirmation
        case associations
        case update
        case rarToolMissing
        case rarToolDownloading
    }

    struct Choice {
        let title: Phrase
        let detail: Phrase
        let warns: Bool
        let isOn: Bool
    }

    var topic: Topic
    var title: Phrase = ""
    var message: Phrase = ""
    var buttons: [Phrase] = []
    var suppression: Phrase?
    var choices: [Choice] = []
}

struct Answer: Equatable {
    var button: Int
    var suppressed = false
    var chosen: [Int] = []
}
