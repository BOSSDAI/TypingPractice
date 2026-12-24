import Foundation

/// The text selected for one typing exercise, either a complete work or an excerpt.
struct Passage: Equatable {
    let text: String

    /// Classifies the selection for practice. A novel can supply both dialogue and quotations.
    let category: PassageCategory

    let metadata: PassageMetadata

    /// Whether the text contains only part of the original work.
    let isExcerpt: Bool

    var characterCount: Int {
        text.count
    }

    /// A full work can exceed the length selected for a single exercise.
    init?(
        text: String, category: PassageCategory, metadata: PassageMetadata, isExcerpt: Bool = false
    ) {
        let normalizedText = PracticeSession.normalizePassageText(text)
        guard !normalizedText.isEmpty, !metadata.license.allSatisfy(\.isWhitespace) else {
            return nil
        }
        self.text = normalizedText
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
