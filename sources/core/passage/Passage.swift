import Foundation

/// The text selected for one typing exercise, either a complete work or an excerpt.
struct Passage: Equatable {
    let text: String

    /// Classifies the selection for practice. A novel can supply both dialogue and quotations.
    let category: PassageCategory?

    /// Manual and built-in passages have no publication details.
    let metadata: PassageMetadata?

    /// Whether the text contains only part of the original work.
    let isExcerpt: Bool

    /// Records a script change separately from line-break cleanup.
    let wasConvertedToSimplifiedChinese: Bool

    var characterCount: Int {
        text.count
    }

    /// Creates a passage from plain text supplied by the user or the app.
    ///
    /// - Parameter text: Raw practice text without publication details.
    init(text: String) {
        self.init(normalizedText: Self.normalizeText(text), category: nil, metadata: nil, isExcerpt: false)
    }

    /// Creates a complete work or excerpt using the original edition's publication details.
    ///
    /// - Parameter text: The body to practice, excluding headings and attribution.
    /// - Parameter category: The practice category assigned to this selection.
    /// - Parameter metadata: Publication details and usage rights for the original edition.
    /// - Parameter isExcerpt: Whether the selection contains only part of the work.
    /// - Returns: A passage, or `nil` if the normalized body is empty or the usage basis is blank.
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

    /// Normalizes line breaks so each one counts as a single Return during practice.
    ///
    /// - Parameter text: The draft or source text before line cleanup.
    /// - Returns: Nonblank lines joined by single newlines, preserving spacing within each line.
    static func normalizeText(_ text: String) -> String {
        text.split(whereSeparator: \.isNewline)
            .filter { !$0.allSatisfy(\.isWhitespace) }
            .joined(separator: "\n")
    }

    /// Keeps a matching work intact and only shortens prose at natural boundaries.
    ///
    /// - Parameter length: The character interval selected for this exercise.
    /// - Returns: A matching passage, or `nil` if no complete selection fits the interval.
    func selectPassage(for length: PassageLengthSelection) -> Passage? {
        guard let category, metadata != nil else {
            return nil
        }
        let count = characterCount
        if category == .classicalPoetry {
            return !isExcerpt && length.range.contains(count) ? self : nil
        }
        if length.range.contains(count) {
            return self
        }
        guard count > length.range.upperBound,
            let excerpt = PassageExcerptSelector(text: text).selectExcerpt(for: length)
        else {
            return nil
        }
        return Passage(excerpt: excerpt, from: self)
    }

    /// Keeps the original conversion history when slicing already simplified text.
    ///
    /// - Parameter excerpt: A continuous part of the prepared practice text.
    /// - Parameter source: The passage supplying the category and attribution.
    private init(excerpt: String, from source: Passage) {
        text = excerpt
        category = source.category
        metadata = source.metadata
        isExcerpt = true
        wasConvertedToSimplifiedChinese = source.wasConvertedToSimplifiedChinese
    }

    /// Compares the text after line cleanup so only script changes count as conversion.
    ///
    /// - Parameter normalizedText: The body after line cleanup and before script conversion.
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
/// All excerpts from that edition share the same publication and attribution details.
struct PassageMetadata: Equatable {
    let title: String?
    let author: String?
    let translator: String?
    let publicationDate: DateComponents?
    let url: URL

    /// The applicable license or the basis for treating this edition as public domain.
    let license: String
    let licenseURL: URL?
    let attribution: String?
}

extension String {
    /// Returns a local Simplified Chinese conversion, falling back to the original on failure.
    var simplifiedChinese: String {
        applyingTransform(StringTransform("Traditional-Simplified"), reverse: false) ?? self
    }
}
