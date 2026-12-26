import Foundation

/// The text selected for one typing exercise, either a complete work or an excerpt.
nonisolated struct Passage: Equatable {
    let text: String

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
        PassageFingerprint(text, position: excerptPosition)
    }

    var characterCount: Int {
        text.count
    }

    /// Keeps the exact characters in a built-in exercise, including distinct forms like 著 and 着.
    ///
    /// - Parameter builtInText: The practice text without headings or separators.
    init(builtInText: String) {
        text = builtInText
        category = nil
        metadata = nil
        isExcerpt = false
        wasConvertedToSimplifiedChinese = false
    }

    /// Creates a passage from text entered or pasted by the user.
    ///
    /// - Parameter text: Raw practice text without publication details.
    init(text: String) {
        self.init(normalizedText: Self.normalizeText(text), category: nil, metadata: nil, isExcerpt: false)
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

    /// Uses the whole work if it fits. Keeps poems whole and splits prose at natural breaks.
    ///
    /// - Parameter length: The range of character counts the user chose.
    /// - Parameter excludedTexts: The current practice text and any previews already shown.
    /// - Returns: A passage in the selected range, or `nil` if none fits.
    func selectPassage(
        for length: PassageLengthSelection, excluding excludedTexts: PassageExclusions = []
    ) -> Passage? {
        guard let category, metadata != nil else {
            return nil
        }
        let count = characterCount
        let fits = length.range.contains(count) && !excludedTexts.contains(text)
        if category == .classicalPoetry && isExcerpt { return nil }
        if !category.allowsShorterExcerpts {
            return fits ? self : nil
        }
        if fits {
            return self
        }
        guard count >= length.range.lowerBound,
            let selection = PassageExcerptSelector(text: text, excluding: excludedTexts)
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
        excerptPosition = position
        text = excerpt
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
        self.text = normalizedText.simplifiedChinese
        wasConvertedToSimplifiedChinese = self.text != normalizedText
        self.category = category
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
    /// Converts the text to Simplified Chinese on this device. Returns the original if that fails.
    var simplifiedChinese: String {
        applyingTransform(StringTransform("Traditional-Simplified"), reverse: false) ?? self
    }
}
