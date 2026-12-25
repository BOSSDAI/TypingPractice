import Foundation

/// A literary work and the Wikisource page revision reviewed for typing practice.
struct WikisourceWork {
    let revisionID: Int
    let title: String
    let author: String
    let category: PassageCategory
    let copyrightTemplate: String
    let publicDomainBasis: String
    let attribution: String

    /// “Reviewed” means we checked the specified page revision for authorship, attribution,
    /// the work’s public-domain status, and which text belongs in the exercise.
    /// The API reports the wiki’s site-wide license. Check each revision separately
    /// because edits can change the text, its boundaries, or the copyright notice.
    static let reviewedWorks = [
        WikisourceWork(
            revisionID: 14221006, title: "陋室銘", author: "劉禹錫", category: .classicalProse,
            copyrightTemplate: "{{唐朝作品}}",
            publicDomainBasis: String(localized: "公有领域（唐代作品）"),
            attribution: String(localized: "中文维基文库《全唐文》卷六〇八"))
    ]

    /// Pairs the practice text with the reviewed work's attribution and permanent link.
    ///
    /// - Parameter wikitext: The source of the verified page revision.
    /// - Parameter sourceURL: The permanent link to that same revision.
    /// - Returns: A passage, or `nil` for unsupported markup, an empty body, a missing
    ///   usage basis, or a copyright notice that differs from the reviewed template.
    /// - Throws: A parsing error if the body boundaries are missing or ambiguous.
    func makePassage(from wikitext: String, sourceURL: URL) throws -> Passage? {
        guard let body = try extractReviewedBody(from: wikitext), let text = cleanBody(body) else {
            return nil
        }
        let metadata = PassageMetadata(
            title: title, author: author, translator: nil, publicationDate: nil,
            url: sourceURL, license: publicDomainBasis, licenseURL: nil, attribution: attribution)
        return Passage(text: text, category: category, metadata: metadata)
    }

    /// Removes editorial markup only inside the verified body. Skip unfamiliar layouts
    /// so template names, notes, and navigation never become typing exercises.
    ///
    /// - Parameter body: Wikitext enclosed by the reviewed body markers.
    /// - Returns: Plain text with explicit line breaks, or `nil` for unsupported markup.
    private func cleanBody(_ body: String) -> String? {
        let comments = #"(?s)<!--.*?-->"#
        let footnotes = #"(?is)<ref\b[^>]*?/\s*>|<ref\b[^>]*>.*?</ref\s*>|<references\s*/>"#
        let text = body
            .replacingOccurrences(of: comments, with: "", options: .regularExpression)
            .replacingOccurrences(of: footnotes, with: "", options: .regularExpression)
            .replacingOccurrences(of: #"(?i)<br\s*/?>"#, with: "\n", options: .regularExpression)

        let unsupportedMarkup = #"(?i)</?[a-z!]|[{}]{2}|\[\[|\]\]|\[https?://|'{2,}|\{\|"#
        guard text.range(of: unsupportedMarkup, options: .regularExpression) == nil else {
            return nil
        }
        return text
    }

    /// Separates the practice text from editorial notes using a single `<onlyinclude>` block.
    ///
    /// - Parameter wikitext: The full page source, including the header and copyright footer.
    /// - Returns: The enclosed text, or `nil` if the footer differs from the reviewed notice.
    /// - Throws: A parsing error if the tags are missing, repeated, or out of order.
    private func extractReviewedBody(from wikitext: String) throws -> String? {
        let openingTags = wikitext.ranges(of: "<onlyinclude>")
        let closingTags = wikitext.ranges(of: "</onlyinclude>")
        guard openingTags.count == 1, let openingTag = openingTags.first,
            closingTags.count == 1, let closingTag = closingTags.first,
            openingTag.upperBound <= closingTag.lowerBound
        else {
            throw URLError(.cannotParseResponse)
        }

        // A template in a note or alongside a conflicting notice is insufficient.
        let footer = wikitext[closingTag.upperBound...].trimmingCharacters(in: .whitespacesAndNewlines)
        guard footer == copyrightTemplate else {
            return nil
        }
        return String(wikitext[openingTag.upperBound..<closingTag.lowerBound])
    }
}
