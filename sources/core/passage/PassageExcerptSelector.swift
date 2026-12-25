/// Finds continuous excerpts using the same Swift character offsets as practice scoring.
struct PassageExcerptSelector {
    private let characters: [Character]

    /// Prepares a source for slicing without losing spaces or internal line breaks.
    ///
    /// - Parameter text: The normalized, simplified body of one work.
    init(text: String) {
        characters = Array(text)
    }

    /// Tries whole paragraphs first, then continuous sentences across paragraph breaks.
    ///
    /// - Parameter length: The inclusive range selected for practice.
    /// - Returns: A longest fitting excerpt, choosing randomly among ties, or `nil` if none fits.
    func selectExcerpt(for length: PassageLengthSelection) -> String? {
        let paragraphs = ranges(of: .paragraph)
        if let range = bestRange(in: paragraphs, matching: length.range) {
            return String(characters[range])
        }
        let sentences = ranges(of: .sentence)
        guard let range = bestRange(in: sentences, matching: length.range) else {
            return nil
        }
        return String(characters[range])
    }

    // MARK: - Natural Boundaries

    private enum Unit {
        case paragraph
        case sentence
    }

    /// Tracks open quotations across line breaks so neither pass can split quoted speech.
    ///
    /// - Parameter unit: Whether to split at paragraph breaks alone or also at sentence endings.
    /// - Returns: Ordered ranges excluding surrounding newlines and retaining closing marks.
    private func ranges(of unit: Unit) -> [Range<Int>] {
        var ranges: [Range<Int>] = []
        var start = 0
        var expectedClosers: [Character] = []
        var hasEnding = false

        for index in characters.indices {
            let character = characters[index]
            if character.isNewline && expectedClosers.isEmpty {
                if !characters[start..<index].allSatisfy(\.isWhitespace) {
                    ranges.append(start..<index)
                }
                start = index + 1
                hasEnding = false
                continue
            }

            // A straight double quote can open the next sentence or close the previous one.
            let closesQuote = character == expectedClosers.last
            let isTrailingMark = closesQuote || Self.closingMarks.contains(character)
            if hasEnding && expectedClosers.isEmpty && !isTrailingMark {
                ranges.append(start..<index)
                start = index
            }
            if closesQuote {
                expectedClosers.removeLast()
            } else if let closer = Self.quotePairs[character] {
                expectedClosers.append(closer)
            }
            if unit == .sentence {
                hasEnding = (hasEnding && isTrailingMark) || isSentenceEnding(at: index)
            }
        }
        let remainder = start..<characters.count
        if !characters[remainder].allSatisfy(\.isWhitespace) {
            ranges.append(remainder)
        }
        return ranges
    }

    /// - Parameter index: Position of a candidate punctuation mark in the source.
    /// - Returns: Whether the mark ends a sentence, excluding periods inside numbers and URLs.
    private func isSentenceEnding(at index: Int) -> Bool {
        let character = characters[index]
        if character == ".", index + 1 < characters.count {
            let next = characters[index + 1]
            return next.isWhitespace || Self.closingMarks.contains(next) || next == "\""
        }
        return Self.sentenceEndings.contains(character)
    }

    private static let sentenceEndings = Set("。！？!?….")
    private static let closingMarks = sentenceEndings.union("”’」』）》〉】〕)]'")
    private static let quotePairs: [Character: Character] = [
        "“": "”", "‘": "’", "「": "」", "『": "』", "\"": "\"",
    ]

    // MARK: - Length Matching

    /// Advances the end only while the entire next unit fits. Gaps between units count
    /// toward the length because the final slice includes the original line breaks.
    ///
    /// - Parameter units: Ordered, nonoverlapping paragraph or sentence ranges.
    /// - Parameter lengths: Accepted character counts, including both bounds.
    /// - Returns: A longest matching range, or `nil` when even the natural boundaries do not fit.
    private func bestRange(in units: [Range<Int>], matching lengths: ClosedRange<Int>) -> Range<Int>? {
        var candidates: [Range<Int>] = []
        var bestLength = lengths.lowerBound
        var end = 0
        for start in units.indices {
            end = max(start, end)
            let lowerBound = units[start].lowerBound
            while end < units.count, units[end].upperBound - lowerBound <= lengths.upperBound {
                end += 1
            }
            guard end > start else {
                continue
            }
            let range = lowerBound..<units[end - 1].upperBound
            guard range.count >= bestLength else {
                continue
            }
            if range.count > bestLength {
                candidates.removeAll(keepingCapacity: true)
                bestLength = range.count
            }
            candidates.append(range)
        }
        return candidates.randomElement()
    }
}
