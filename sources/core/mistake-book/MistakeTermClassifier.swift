/// One occurrence in the passage. All offsets count Swift characters from zero.
struct MistakeTerm: Equatable {
    let text: String
    let range: Range<Int>
    let mistakePositions: [Int]

    var isPhrase: Bool { range.count > 1 }
}

/// Groups mistakes by the last confirmed input that supplied each surviving character.
struct MistakeTermClassifier {
    // Each surviving character needs only the ID of its last commit.
    private var commitIDs: [Int] = []
    private var nextID = 0

    /// Assigns one commit ID to the confirmed span, keeping the untouched tail's IDs.
    mutating func recordCommit(in range: Range<Int>, totalCount: Int) {
        let untouchedCount = totalCount - range.upperBound
        let replacedEnd = commitIDs.count - untouchedCount
        commitIDs.replaceSubrange(
            range.lowerBound..<replacedEnd, with: repeatElement(nextID, count: range.count))
        nextID += 1
    }

    /// Returns one suggestion per affected run, in passage order, even for repeated terms.
    /// Punctuation and whitespace stand alone so a trailing comma never becomes part of a word.
    func classify(in passage: [Character], mistakePositions: Set<Int>) -> [MistakeTerm] {
        guard !mistakePositions.isEmpty else { return [] }
        let count = min(passage.count, commitIDs.count)
        var terms: [MistakeTerm] = []
        var start = 0
        while start < count {
            var end = start + 1
            if !isSeparator(passage[start]) {
                while end < count, commitIDs[end] == commitIDs[start], !isSeparator(passage[end]) {
                    end += 1
                }
            }

            let range = start..<end
            let mistakes = range.filter(mistakePositions.contains)
            if !mistakes.isEmpty {
                terms.append(
                    MistakeTerm(
                        text: String(passage[range]), range: range, mistakePositions: mistakes))
            }
            start = end
        }
        return terms
    }

    private func isSeparator(_ character: Character) -> Bool {
        character.isWhitespace || character.isPunctuation
    }
}
