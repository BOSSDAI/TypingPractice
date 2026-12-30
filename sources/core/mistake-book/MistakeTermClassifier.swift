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

    /// Records the editor's confirmed span, falling back to the minimal diff for snapshots.
    ///
    /// - Parameters:
    ///   - removedCount: Length of the old suffix the editor sent for rescoring.
    ///   - trailingCount: Unedited characters at the end of that suffix, if known.
    ///   - changedRange: Minimal changed range in the updated text, empty for a deletion.
    ///   - totalCount: Updated length, including input beyond the passage.
    mutating func recordCommit(
        replacingSuffixOfLength removedCount: Int, unchangedTrailingCount trailingCount: Int?,
        changedRange: Range<Int>, totalCount: Int
    ) {
        // An IME can replace 喜号 with 喜好 while changing only 号. A combining mark
        // can also change the character just before the editor's replacement.
        let start = min(commitIDs.count - removedCount, changedRange.lowerBound)
        let range: Range<Int>
        if let trailingCount, (0...removedCount).contains(trailingCount),
            start <= totalCount - trailingCount
        {
            range = start..<(totalCount - trailingCount)
        } else {
            range = changedRange
        }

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
