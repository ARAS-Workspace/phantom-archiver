import Foundation

/// @witness RarOutputTests
/// @witness LargeFileTests.testRarNamesEachFileWhileItPacksThem
struct RarOutput {
    private(set) var log = ""
    private var line = Data()
    private var file: String?
    private var percent = -1

    private static let verbs = [
        "Extracting", "Adding", "Testing", "Updating", "Creating", "Compressing", "Fresh", "Calculating",
    ]
    private static let percentRegex = NSRegularExpression(literal: #"^(\d{1,3})%( \d+)?$"#)
    private static let tailRegex = NSRegularExpression(literal: #"\s*(\d{1,3}%|OK|Failed|CRC failed)\s*$"#)

    mutating func read(_ data: Data) -> [RarJob.Event] {
        line.append(data)
        var events: [RarJob.Event] = []
        while let newline = line.firstIndex(of: 0x0A) {
            let text = Self.text(line[line.startIndex..<newline])
            line.removeSubrange(line.startIndex...newline)
            log += Self.screen(text) + "\n"
            events += parse(text, finished: true)
        }
        guard !line.isEmpty else { return events }
        events += parse(Self.text(line), finished: false)
        if line.count > 64 * 1024, let first = line.firstIndex(of: 0x08), let last = line.lastIndex(of: 0x08), first < last {
            line.removeSubrange(line.index(after: first)...last)
        }
        return events
    }

    mutating func finish() {
        guard !line.isEmpty else { return }
        log += Self.screen(Self.text(line))
        line.removeAll()
    }

    private mutating func parse(_ text: String, finished: Bool) -> [RarJob.Event] {
        let pieces = Self.pieces(of: text)
        guard let head = pieces.first else { return [] }
        var events: [RarJob.Event] = []
        let rewritten = text.contains("\u{8}")
        if finished || rewritten || text.hasSuffix("    "),
           let named = Self.name(in: head, endsWithStatus: finished && !rewritten), !continues(named) {
            file = named.name
            percent = -1
            events.append(.file(named.name))
        }
        if let value = pieces.reversed().lazy.compactMap(Self.percentage).first, value > percent {
            percent = value
            events.append(.progress(value))
        }
        return events
    }

    private func continues(_ named: (name: String, nextVolume: Bool)) -> Bool {
        guard let file else { return false }
        return file == named.name || (named.nextVolume && file.hasSuffix("/" + named.name))
    }

    private static func name(in head: String, endsWithStatus: Bool) -> (name: String, nextVolume: Bool)? {
        let text = head.trimmingCharacters(in: .whitespaces)
        var candidate: String?
        let nextVolume = text.hasPrefix("... ")
        if nextVolume {
            candidate = String(text.dropFirst(4))
        } else if let verb = verbs.first(where: { text.hasPrefix($0 + " ") }) {
            let rest = text.dropFirst(verb.count).trimmingCharacters(in: .whitespaces)
            guard !rest.hasPrefix("from "), !rest.hasPrefix("archive ") else { return nil }
            candidate = rest
        }
        guard var name = candidate else { return nil }
        while endsWithStatus, let match = tailRegex.firstMatch(in: name, range: NSRange(name.startIndex..., in: name)) {
            name = (name as NSString).substring(to: match.range.location)
        }
        name = name.trimmingCharacters(in: .whitespaces)
        return name.isEmpty ? nil : (name, nextVolume)
    }

    private static func percentage(in piece: String) -> Int? {
        let text = piece.trimmingCharacters(in: .whitespaces)
        guard let match = percentRegex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
              let range = Range(match.range(at: 1), in: text) else { return nil }
        return Int(text[range])
    }

    private static func pieces(of text: String) -> [String] {
        text.components(separatedBy: "\u{8}").filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
    }

    private static func screen(_ text: String) -> String {
        pieces(of: text).filter { percentage(in: $0) == nil }.joined(separator: " ")
    }

    private static func text(_ bytes: Data) -> String { bytes.lossyUTF8 }
}
