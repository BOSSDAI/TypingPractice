import CryptoKit
import Foundation

/// A literary work and the Wikisource page revision reviewed for typing practice.
struct WikisourceWork {
    let revisionID: Int
    let title: String
    let author: String
    let category: PassageCategory
    let body: Body
    let publicDomainBasis: String
    let attribution: String
    var displayTitle: String?

    enum Body {
        case onlyInclude(footer: String)
        /// One-based, inclusive lines of the exact UTF-8 revision, including blank lines.
        case lines(ClosedRange<Int>, characterCount: Int, sha256: String)
    }

    /// Skip downloads that cannot fit. Always check the cleaned result again.
    func canMatch(_ length: PassageLengthSelection) -> Bool {
        guard case .lines(_, let count, _) = body else { return true }
        return category == .classicalPoetry
            ? length.range.contains(count) : count >= length.range.lowerBound
    }

    /// “Reviewed” means we checked the author, how to credit the source,
    /// whether the work is in the public domain, and which text to use for practice.
    /// The API lists one license for the whole site. We check each version because
    /// edits can change the text, where it starts and ends, or the copyright notice.
    static let reviewedWorks = [
        WikisourceWork(
            revisionID: 14221006, title: "陋室銘", author: "劉禹錫", category: .classicalProse,
            body: .onlyInclude(footer: "{{唐朝作品}}"),
            publicDomainBasis: String(localized: "公有领域（唐代作品）"),
            attribution: String(localized: "中文维基文库贡献者 ·《全唐文》卷六〇八"))
    ]

    /// Adds the source credits and a permanent link to the practice text.
    ///
    /// - Parameter wikitext: The source text of the page version we checked.
    /// - Parameter sourceURL: The permanent link to that same revision.
    /// - Returns: A passage, or `nil` if the page uses unsupported markup, the text or license
    ///   is blank, or the copyright notice does not match the one we checked.
    /// - Throws: A parsing error if the tags do not mark exactly one block of text.
    func makePassage(from wikitext: String, sourceURL: URL) throws -> Passage? {
        guard let body = try extractReviewedBody(from: wikitext), let text = cleanBody(body) else {
            return nil
        }
        let metadata = PassageMetadata(
            title: displayTitle ?? title, author: author, translator: nil, publicationDate: nil,
            url: sourceURL, license: String(localized: "\(publicDomainBasis) · 整理 CC BY-SA 4.0"),
            licenseURL: URL(string: "https://creativecommons.org/licenses/by-sa/4.0/deed.zh-hans"),
            attribution: attribution)
        let passage = Passage(text: text, category: category, metadata: metadata)
        if case .lines(_, let count, _) = self.body, passage?.characterCount != count {
            return nil
        }
        return passage
    }

    /// Removes markup from the practice text. Skips unknown layouts to keep
    /// template names, notes, and navigation links out of the exercise.
    ///
    /// - Parameter body: The reviewed portion of the page.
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

    /// For fixed line ranges the digest also covers the header, notes and license footer.
    ///
    /// - Parameter wikitext: The full page source, including the header and copyright footer.
    /// - Returns: The selected lines or tagged body, or `nil` if the copyright notice has changed.
    /// - Throws: A parsing error if the tags are missing, repeated, or out of order.
    private func extractReviewedBody(from wikitext: String) throws -> String? {
        switch body {
        case .onlyInclude(let footer):
            return try extractOnlyInclude(from: wikitext, copyrightTemplate: footer)
        case .lines(let range, _, let expectedDigest):
            let digest = SHA256.hash(data: Data(wikitext.utf8))
            guard digest.map({ String(format: "%02x", $0) }).joined() == expectedDigest else {
                return nil
            }
            let lines = wikitext.components(separatedBy: "\n")
            guard range.lowerBound > 0, range.upperBound <= lines.count else { return nil }
            return lines[(range.lowerBound - 1)..<range.upperBound].joined(separator: "\n")
        }
    }

    private func extractOnlyInclude(from wikitext: String, copyrightTemplate: String) throws
        -> String?
    {
        let openingTags = wikitext.ranges(of: "<onlyinclude>")
        let closingTags = wikitext.ranges(of: "</onlyinclude>")
        guard openingTags.count == 1, let openingTag = openingTags.first,
            closingTags.count == 1, let closingTag = closingTags.first,
            openingTag.upperBound <= closingTag.lowerBound
        else {
            throw URLError(.cannotParseResponse)
        }

        // The copyright template must appear on its own after the closing tag.
        let footer = wikitext[closingTag.upperBound...].trimmingCharacters(
            in: .whitespacesAndNewlines)
        guard footer == copyrightTemplate else {
            return nil
        }
        return String(wikitext[openingTag.upperBound..<closingTag.lowerBound])
    }
}
