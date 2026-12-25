/// Counts Swift characters in each excerpt the same way the practice session does.
struct PassageExcerptSelector {
    private let characters: [Character]
    private let excludedTexts: Set<String>

    /// Keeps spaces and line breaks when preparing the text for selection.
    ///
    /// - Parameter text: The cleaned text of one work in Simplified Chinese.
    /// - Parameter excludedTexts: Text already in use or shown in this preview window.
    init(text: String, excluding excludedTexts: Set<String> = []) {
        characters = Array(text)
        self.excludedTexts = excludedTexts
    }

    /// Tries whole paragraphs first, then consecutive sentences, even across paragraphs.
    ///
    /// - Parameter length: The range of character counts the user chose.
    /// - Returns: The longest excerpt that fits, or `nil` if none fits. Picks randomly among ties.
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

    /// Keeps a quote together even when it continues on the next line.
    ///
    /// - Parameter unit: Whether to split at paragraph breaks alone or also at sentence endings.
    /// - Returns: Ranges in text order, with closing marks included and outer line breaks removed.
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

    /// - Parameter index: The position of the punctuation mark to check.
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

    /// Adds the next sentence or paragraph only if it fits. Line breaks count
    /// because the excerpt keeps them.
    ///
    /// - Parameter units: Ordered, nonoverlapping paragraph or sentence ranges.
    /// - Parameter lengths: Accepted character counts, including both bounds.
    /// - Returns: The longest range that fits, or `nil` if none fits.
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
            // If the user has seen this excerpt, try a shorter one with the same start.
            for last in (start..<end).reversed() {
                let range = lowerBound..<units[last].upperBound
                guard range.count >= bestLength else { break }
                if !excludedTexts.isEmpty && excludedTexts.contains(String(characters[range])) {
                    continue
                }
                if range.count > bestLength {
                    candidates.removeAll(keepingCapacity: true)
                    bestLength = range.count
                }
                candidates.append(range)
                break
            }
        }
        return candidates.randomElement()
    }
}
