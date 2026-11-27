import Foundation

/// @witness CompressOptionsTests
/// @witness PrefsStoreTests.testSavedValuesOutOfRangeReadAsTheNearestKnown
enum CompressionLevel: Int, CaseIterable {
    case store, fastest, fast, normal, good, best

    var key: String {
        switch self {
        case .store: "level_store"
        case .fastest: "level_fastest"
        case .fast: "level_fast"
        case .normal: "level_normal"
        case .good: "level_good"
        case .best: "level_best"
        }
    }

    var mx: Int32 {
        switch self {
        case .store: 0
        case .fastest: 1
        case .fast: 3
        case .normal: 5
        case .good: 7
        case .best: 9
        }
    }

    static func nearest(_ value: Int) -> CompressionLevel { allCases[max(0, min(allCases.count - 1, value))] }
}
