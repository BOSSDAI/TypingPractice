import Foundation

/// Four exercises share the three ordered groups in the bundled character list.
enum CommonCharacterExercise: String, CaseIterable {
    case first500 = "前500"
    case middle500 = "中500"
    case last500 = "后500"
    case first1500 = "前1500"

    /// Loads a group or the complete list without the file's headings and line breaks.
    ///
    /// - Returns: A passage in the original order, or `nil` if the resource is missing or invalid.
    func loadPassage() -> Passage? {
        guard let url = Bundle.main.url(forResource: "常用汉字前1500", withExtension: "txt"),
            let source = try? String(contentsOf: url, encoding: .utf8)
        else {
            return nil
        }

        var lines = source.split(whereSeparator: \.isNewline).makeIterator()
        var text = ""
        for group in [Self.first500, .middle500, .last500] {
            guard let heading = lines.next(), heading == group.rawValue,
                let characters = lines.next(), characters.count == 500
            else {
                return nil
            }
            if self == group || self == .first1500 {
                text += characters
            }
        }
        return Passage(builtInText: text)
    }
}
