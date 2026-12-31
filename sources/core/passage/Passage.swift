import Foundation

/// The text selected for one typing exercise, either a complete work or an excerpt.
nonisolated struct Passage: Equatable {
    /// The loaded text before shuffling, used for source matching and restoring the order.
    let originalText: String
    private var shuffledText: String?
    nonisolated enum Source: String {
        case initial, editor, clipboard, builtIn, online, mistakeBook, personalArticle
    }

    private(set) var source: Source = .editor
    var isTermDrill: Bool { source == .mistakeBook }

    private var originalTerms: [String]?
    private var shuffledTerms: [String]?

    /// The current word and character groups for a drill containing at least one phrase.
    var practiceTerms: [String]? {
        shuffledTerms ?? originalTerms
    }

    /// Returns the intended scoring units even when a drill consists entirely of single characters.
    var drillRanges: [Range<Int>]? {
        guard isTermDrill else { return nil }
        guard let practiceTerms else { return (0..<characterCount).map { $0..<($0 + 1) } }
        var start = 0
        return practiceTerms.map { term in
            let end = start + term.count
            defer { start = end }
            return start..<end
        }
    }

    /// The exact character order displayed and scored for this attempt.
    var text: String {
        shuffledText ?? originalText
    }

    var isShuffled: Bool {
        shuffledText != nil
    }

    /// Word drills keep each term intact, while ordinary passages move individual characters.
    var canShuffle: Bool {
        if let practiceTerms {
            return practiceTerms.contains { $0 != practiceTerms.first }
        }
        guard let first = text.first(where: { !$0.isWhitespace }) else {
            return false
        }
        return text.contains { !$0.isWhitespace && $0 != first }
    }

    /// The category for this exercise. The same novel can provide both dialogue and quotes.
    let category: PassageCategory?

    /// Manual and built-in passages have no publication details.
    let metadata: PassageMetadata?

    /// Whether the text contains only part of the original work.
    let isExcerpt: Bool

    /// Tracks whether any characters changed when converting to Simplified Chinese.
    let wasConvertedToSimplifiedChinese: Bool

    private(set) var excerptPosition: ExcerptPosition?

    var fingerprint: PassageFingerprint {
        PassageFingerprint(originalText, position: excerptPosition, author: metadata?.author)
    }

    var characterCount: Int {
        text.count
    }

    /// Keeps the exact characters in a built-in exercise, including distinct forms like 著 and 着.
    ///
    /// - Parameter builtInText: The practice text without headings or separators.
    init(builtInText: String) {
        source = .builtIn
        originalText = builtInText
        category = nil
        metadata = nil
        isExcerpt = false
        wasConvertedToSimplifiedChinese = false
    }

    /// Preserve the user's spelling and punctuation while normalizing paragraph breaks.
    init(personalArticle: PersonalArticle) {
        self.init(builtInText: Self.normalizeText(personalArticle.content))
        source = .personalArticle
    }

    /// Keeps the selected spellings and groups mixed drills by term, including single characters.
    init(practiceTerms: [String]) {
        self.init(builtInText: practiceTerms.joined())
        source = .mistakeBook
        if practiceTerms.contains(where: { $0.count > 1 }) {
            originalTerms = practiceTerms
        }
    }

    /// Creates a passage from text entered or pasted by the user.
    ///
    /// - Parameter text: Raw practice text without publication details.
    /// - Parameter source: The origin to retain across shuffles and restarts.
    init(text: String, source: Source = .editor) {
        self.init(normalizedText: Self.normalizeText(text), category: nil, metadata: nil, isExcerpt: false)
        self.source = source
    }

    /// Creates a whole work or an excerpt with details about the original work.
    ///
    /// - Parameter text: The practice text without the title or source details.
    /// - Parameter category: The category for this exercise.
    /// - Parameter metadata: Publication details and usage rights for the original edition.
    /// - Parameter isExcerpt: Whether the selection contains only part of the work.
    /// - Returns: A passage, or `nil` if the cleaned text or license is blank.
    init?(
        text: String, category: PassageCategory, metadata: PassageMetadata, isExcerpt: Bool = false
    ) {
        let normalizedText = Self.normalizeText(text)
        guard !normalizedText.isEmpty, !metadata.license.allSatisfy(\.isWhitespace) else {
            return nil
        }
        self.init(
            normalizedText: normalizedText, category: category, metadata: metadata, isExcerpt: isExcerpt)
    }

    /// Removes blank lines and leaves one line break between the remaining lines.
    ///
    /// - Parameter text: The draft or source text before line cleanup.
    /// - Returns: One newline between nonblank lines. Spaces within each line stay unchanged.
    static func normalizeText(_ text: String) -> String {
        text.split(whereSeparator: \.isNewline)
            .filter { !$0.allSatisfy(\.isWhitespace) }
            .joined(separator: "\n")
    }

    /// Shuffles whole practice terms or individual characters, preserving passage whitespace.
    ///
    /// - Returns: A copy with a new practice order, or the same passage if no other order exists.
    func shufflingCharacters() -> Passage {
        if let practiceTerms {
            guard canShuffle else { return self }
            var passage = self
            var order = practiceTerms.shuffled()
            if order == practiceTerms, let other = order.firstIndex(where: { $0 != order.first }) {
                order.swapAt(0, other)
            }
            // Different term orders can spell the same text, e.g. "人" and "人人".
            passage.shuffledTerms = order == originalTerms ? nil : order
            passage.shuffledText = passage.shuffledTerms?.joined()
            return passage
        }
        let characters = Array(text)
        let positions = characters.indices.filter { !characters[$0].isWhitespace }
        guard let first = positions.first,
            let different = positions.first(where: { characters[$0] != characters[first] })
        else {
            return self
        }

        var reordered = characters
        for (destination, source) in zip(positions, positions.shuffled()) {
            reordered[destination] = characters[source]
        }
        // A random permutation can leave the text unchanged, especially in short exercises.
        if reordered == characters {
            reordered.swapAt(first, different)
        }

        var passage = self
        let result = String(reordered)
        passage.shuffledText = result == originalText ? nil : result
        return passage
    }

    /// Restores the order from the source without reloading or converting the passage.
    ///
    /// - Returns: The same passage with its original character order and source details.
    func restoringOriginalOrder() -> Passage {
        var passage = self
        passage.shuffledText = nil
        passage.shuffledTerms = nil
        return passage
    }

    /// Uses the whole work if it fits. Keeps poems whole and splits prose at natural breaks.
    ///
    /// - Parameter length: The range of character counts the user chose.
    /// - Parameter exclusions: The current practice text and any previews already shown.
    /// - Returns: A passage in the selected range, or `nil` if none fits.
    func selectPassage(
        for length: PassageLengthSelection, excluding exclusions: PassageExclusions = []
    ) -> Passage? {
        guard let category, metadata != nil else {
            return nil
        }
        let count = characterCount
        let fits = length.range.contains(count) && !exclusions.contains(text)
        if category == .classicalPoetry && isExcerpt { return nil }
        if !category.allowsShorterExcerpts {
            return fits ? self : nil
        }
        if fits {
            return self
        }
        guard count >= length.range.lowerBound,
            let selection = PassageExcerptSelector(text: text, excluding: exclusions)
                .selectExcerpt(for: length)
        else {
            return nil
        }
        return Passage(excerpt: selection.text, position: selection.position, from: self)
    }

    /// Copies the conversion flag because the source text is already in Simplified Chinese.
    ///
    /// - Parameter excerpt: The part of the source text chosen for practice.
    /// - Parameter position: Character offsets in the normalized source.
    /// - Parameter source: The passage that provides the category and source details.
    private init(excerpt: String, position: ExcerptPosition, from source: Passage) {
        self.source = source.source
        excerptPosition = position
        originalText = excerpt
        category = source.category
        metadata = source.metadata
        isExcerpt = true
        wasConvertedToSimplifiedChinese = source.wasConvertedToSimplifiedChinese
    }

    /// Compares the text before and after conversion so line breaks do not affect the result.
    ///
    /// - Parameter normalizedText: The cleaned text before conversion to Simplified Chinese.
    /// - Parameter category: The practice category, or `nil` for plain text.
    /// - Parameter metadata: The original edition's details, or `nil` for plain text.
    /// - Parameter isExcerpt: Whether the selection is an excerpt of the original work.
    private init(
        normalizedText: String, category: PassageCategory?, metadata: PassageMetadata?, isExcerpt: Bool
    ) {
        originalText = normalizedText.simplifiedChinese
        wasConvertedToSimplifiedChinese = originalText != normalizedText
        self.category = category
        if metadata != nil { source = .online }
        self.metadata = metadata
        self.isExcerpt = isExcerpt
    }
}

/// Describes the original work and the edition used for practice.
/// All excerpts from this edition share the same source and author credits.
nonisolated struct PassageMetadata: Equatable {
    let title: String?
    let author: String?
    let translator: String?
    let publicationDate: DateComponents?
    let url: URL

    /// The license or the reason this edition is in the public domain.
    let license: String
    let licenseURL: URL?
    let attribution: String?
    /// Parent directory carrying the credits and license for a chapter.
    var editionURL: URL?
}

nonisolated extension String {
    /// Simplifies Chinese characters and converts corner quotes to curly quotes for typing.
    var simplifiedChinese: String {
        let simplified = applyingTransform(StringTransform("Traditional-Simplified"), reverse: false)
        return (simplified ?? self).convertingCornerQuotes()
    }

    private func convertingCornerQuotes() -> String {
        guard rangeOfCharacter(from: CharacterSet(charactersIn: "「」『』")) != nil else {
            return self
        }

        // Some editions already use “…” around a nested 「…」.
        var insideDoubleQuotes = false
        var result = ""
        result.reserveCapacity(utf8.count)
        for character in self {
            switch character {
            case "“":
                insideDoubleQuotes = true
                result.append(character)
            case "”":
                insideDoubleQuotes = false
                result.append(character)
            case "「": result.append(insideDoubleQuotes ? "‘" : "“")
            case "」": result.append(insideDoubleQuotes ? "’" : "”")
            case "『": result.append("‘")
            case "』": result.append("’")
            default: result.append(character)
            }
        }
        return result
    }
}
