import Foundation

/// Counts Swift characters in each excerpt the same way the practice session does.
nonisolated struct PassageExcerptSelector {
    private let sourceDigest: Data
    private let characters: [Character]
    private let exclusions: PassageExclusions

    /// Keeps spaces and line breaks when preparing the text for selection.
    ///
    /// - Parameter text: The cleaned text of one work in Simplified Chinese.
    /// - Parameter exclusions: Texts and overlapping excerpts to skip during selection.
    init(text: String, excluding exclusions: PassageExclusions = []) {
        sourceDigest = PassageFingerprint(text).digest
        characters = Array(text)
        self.exclusions = exclusions
    }

    /// Tries whole paragraphs first, then consecutive sentences, even across paragraphs.
    ///
    /// - Parameter length: The range of character counts the user chose.
    /// - Returns: The longest excerpt that fits, or `nil` if none fits. Picks randomly among ties.
    func selectExcerpt(for length: PassageLengthSelection)
        -> (text: String, position: ExcerptPosition)?
    {
        let range =
            findBestRange(in: findSegmentRanges(for: .paragraph), matching: length.range)
            ?? findBestRange(in: findSegmentRanges(for: .sentence), matching: length.range)
        guard let range else {
            return nil
        }
        let position = ExcerptPosition(sourceDigest: sourceDigest, range: range)
        return (String(characters[range]), position)
    }

    // MARK: - Paragraph and Sentence Boundaries

    private enum TextUnit {
        case paragraph
        case sentence
    }

    /// Keeps a quote together even when it continues on the next line.
    ///
    /// - Parameter unit: Whether to split at paragraph breaks alone or also at sentence endings.
    /// - Returns: Ranges in text order, with closing marks included and outer line breaks removed.
    private func findSegmentRanges(for unit: TextUnit) -> [Range<Int>] {
        var completedSegmentRanges: [Range<Int>] = []
        var currentSegmentStartIndex = 0
        var expectedClosers: [Character] = []
        var hasEnding = false

        for index in characters.indices {
            let character = characters[index]
            if character.isNewline && expectedClosers.isEmpty {
                if !characters[currentSegmentStartIndex..<index].allSatisfy(\.isWhitespace) {
                    completedSegmentRanges.append(currentSegmentStartIndex..<index)
                }
                currentSegmentStartIndex = index + 1
                hasEnding = false
                continue
            }

            // A straight double quote can open the next sentence or close the previous one.
            let closesQuote = character == expectedClosers.last
            let isTrailingMark = closesQuote || Self.closingMarks.contains(character)
            if hasEnding && expectedClosers.isEmpty && !isTrailingMark {
                completedSegmentRanges.append(currentSegmentStartIndex..<index)
                currentSegmentStartIndex = index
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
        let remainder = currentSegmentStartIndex..<characters.count
        if !characters[remainder].allSatisfy(\.isWhitespace) {
            completedSegmentRanges.append(remainder)
        }
        return completedSegmentRanges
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
    /// - Parameter segmentRanges: Ordered, nonoverlapping paragraph or sentence ranges.
    /// - Parameter lengths: Accepted character counts, including both bounds.
    /// - Returns: The longest range that fits, or `nil` if none fits.
    private func findBestRange(in segmentRanges: [Range<Int>], matching lengths: ClosedRange<Int>)
        -> Range<Int>?
    {
        var candidates: [Range<Int>] = []
        var bestLength = lengths.lowerBound
        var endSegmentIndexExclusive = 0
        for startSegmentIndex in segmentRanges.indices {
            endSegmentIndexExclusive = max(startSegmentIndex, endSegmentIndexExclusive)
            let startCharacterIndex = segmentRanges[startSegmentIndex].lowerBound
            while endSegmentIndexExclusive < segmentRanges.count,
                segmentRanges[endSegmentIndexExclusive].upperBound - startCharacterIndex
                    <= lengths.upperBound
            {
                endSegmentIndexExclusive += 1
            }
            // If the user has seen this excerpt, try a shorter one with the same start.
            for lastSegmentIndex in (startSegmentIndex..<endSegmentIndexExclusive).reversed() {
                let range = startCharacterIndex..<segmentRanges[lastSegmentIndex].upperBound
                guard range.count >= bestLength else { break }
                // Once one range qualifies, ties can wait until the random draw.
                // Verify a longer range before giving up the shorter alternatives.
                if candidates.isEmpty || range.count > bestLength {
                    guard !isExcluded(range) else { continue }
                    candidates.removeAll(keepingCapacity: true)
                    bestLength = range.count
                }
                candidates.append(range)
                break
            }
        }
        guard let firstEligibleRange = candidates.first else { return nil }
        candidates.shuffle()
        return candidates.first { $0 == firstEligibleRange || !isExcluded($0) }
    }

    private func isExcluded(_ range: Range<Int>) -> Bool {
        let position = ExcerptPosition(sourceDigest: sourceDigest, range: range)
        return exclusions.contains(String(characters[range]), at: position)
    }
}
