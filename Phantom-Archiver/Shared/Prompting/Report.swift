import Foundation

struct Report: Equatable {
    enum Kind: Equatable { case error, info }
    var kind: Kind
    var title = ""
    var detail: String
    var details: String?
}
