import Foundation

nonisolated extension WikisourceEdition {
    /// Selects a complete exchange at random from a linked dialogue chapter.
    ///
    /// Horizontal rules separate exchanges. Each turn stays on its own line.
    /// An exchange must contain a question and end with a statement or exclamation.
    ///
    /// - Parameter chapter: A revision of a chapter linked from this edition on the same site.
    /// - Parameter length: The character count range for the entire exchange, including line breaks.
    /// - Parameter excluding: Practice and preview texts to skip after conversion to Simplified Chinese.
    /// - Returns: A passage credited to this edition and linked to the chapter revision,
    ///   or `nil` if the chapter is unsupported or no eligible exchange fits.
    func conversation(
        in chapter: WikiRevision, length: PassageLengthSelection, excluding: PassageExclusions
    ) -> Passage? {
        guard chapter.site == page.site, chapters.contains(chapter.title),
            !chapter.source.containsMarkup(WikisourceMarkupPattern.unsupportedConversationMarkup)
        else {
            return nil
        }
        let chapterMetadata = metadata(for: chapter)
        let dialogueBlocks = chapter.source.components(separatedBy: "\n----")
        for dialogueBlock in dialogueBlocks.shuffled() {
            let bulletedLines = dialogueBlock.split(whereSeparator: \.isNewline).map {
                String($0).trimmedText
            }
            guard bulletedLines.count >= 2, bulletedLines.allSatisfy({
                $0.hasPrefix("* ")
            }) else {
                continue
            }
            let speakerTurns = bulletedLines.map {
                String($0.dropFirst(2)).trimmedText
            }
            guard speakerTurns.contains(where: {
                $0.hasSuffix("？")
            }),
                speakerTurns.last?.hasSuffix("？") == false,
                speakerTurns.allSatisfy({
                    $0.last.map("。？！".contains) == true
                }),
                let dialogueText = speakerTurns.joined(separator: "\n").cleanedText,
                let matchingPassage = Passage(
                    text: dialogueText, category: .dailyConversation, metadata: chapterMetadata, isExcerpt: true)?
                    .selectPassage(for: length, excluding: excluding)
            else {
                continue
            }
            return matchingPassage
        }
        return nil
    }
}

nonisolated extension WikiRevision {
    /// Extracts a complete introductory paragraph from this Wikipedia revision.
    ///
    /// The paragraph must introduce the article's subject in bold before the first
    /// section heading. The cleaned text must start with the subject and end with `。`.
    ///
    /// - Parameter length: The character count range for the entire cleaned, simplified paragraph.
    /// - Parameter excluding: Practice and preview texts to skip after conversion to Simplified Chinese.
    /// - Returns: A passage linked to this revision, or `nil` if the page or paragraph
    ///   is unsupported, the paragraph falls outside the range, or its text is excluded.
    func encyclopediaEntry(length: PassageLengthSelection, excluding: PassageExclusions) -> Passage? {
        guard site == .wikipedia, !title.containsMarkup(WikisourceMarkupPattern.excludedArticleTitle),
            !source.containsMarkup(WikisourceMarkupPattern.excludedArticleTemplate)
        else {
            return nil
        }
        let articleSubject = String(title.prefix {
            $0 != "(" && $0 != "（"
        }).trimmedText.simplifiedChinese
        let leadMarkup = source.components(separatedBy: "\n==").first ?? ""
        let leadParagraphs = leadMarkup.components(separatedBy: "\n\n")
        for paragraphMarkup in leadParagraphs {
            let paragraphLines = paragraphMarkup.components(separatedBy: "\n")
            guard let firstBoldLineIndex = paragraphLines.firstIndex(where: {
                $0.hasPrefix("'''")
            }),
                paragraphLines[..<firstBoldLineIndex].allSatisfy({
                    $0.hasPrefix("{{") && $0.hasSuffix("}}")
                })
            else {
                continue
            }
            let unlinkedParagraph = paragraphLines[firstBoldLineIndex...].joined(separator: "\n")
                .replaceMarkup(WikisourceMarkupPattern.pipedArticleLink, with: "$1")
                .replaceMarkup(WikisourceMarkupPattern.plainArticleLink, with: "$1")
                .replacingOccurrences(of: "'''", with: "")
            guard let paragraphText = unlinkedParagraph.cleanedText, paragraphText.hasSuffix("。"), !articleSubject.isEmpty,
                paragraphText.simplifiedChinese.hasPrefix(articleSubject)
            else {
                return nil
            }
            let articleMetadata = PassageMetadata(
                title: title, author: nil, translator: nil, publicationDate: nil,
                url: permalink, license: "CC BY-SA 4.0",
                licenseURL: WikiSite.ccBySA4LicenseURL,
                attribution: String(localized: "中文维基百科贡献者"))
            return Passage(
                text: paragraphText, category: .encyclopedia, metadata: articleMetadata, isExcerpt: true)?
                .selectPassage(for: length, excluding: excluding)
        }
        return nil
    }
}
