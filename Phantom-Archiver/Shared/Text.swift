import Foundation

extension Data {
    var lossyUTF8: String {
        // swiftlint:disable:next optional_data_string_conversion
        String(decoding: self, as: UTF8.self)
    }
}

extension NSRegularExpression {
    convenience init(literal pattern: String) {
        do {
            try self.init(pattern: pattern)
        } catch {
            preconditionFailure("\(pattern): \(error)")
        }
    }
}
