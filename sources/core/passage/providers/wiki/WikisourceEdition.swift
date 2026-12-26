import Foundation

/// Read the credits and the rights notice from the same revision as the body.
nonisolated struct WikisourceEdition {
    let page: WikiRevision
    let author: String
    let translator: String?
    let year: Int?
    let copyrightNotice: String
    let body: String
    let genre: String
    let collection: String
    let marked: Bool

    /// Parses the edition's credits, rights notice, and body from a single revision.
    ///
    /// - Parameter page: The top-level Wikisource page containing the work or its chapter links.
    /// - Returns: An edition, or `nil` if the page layout, credits, or rights notice are unsupported.
    init?(_ page: WikiRevision) {
        let source = page.source.replaceMarkup(WikisourceMarkupPattern.htmlComment, with: "")
            .trimmedText
        guard page.site == .wikisource, !page.title.contains("/"),
            !source.containsMarkup(WikisourceMarkupPattern.excludedPageTemplate),
            let headerRange = source.range(
                of: WikisourceMarkupPattern.header, options: .regularExpression)
        else {
            return nil
        }

        let fields = String(source[headerRange])
            .replaceMarkup(WikisourceMarkupPattern.headerPrefix, with: "|")
            .replaceMarkup(WikisourceMarkupPattern.nestedTemplate, with: "<template>")
            .replaceMarkup(WikisourceMarkupPattern.wikiLink, with: "<link>")
        guard let author = fields.extractCredits(for: "author"),
            !fields.containsMarkup(WikisourceMarkupPattern.unsupportedTranslatorField),
            !fields.containsMarkup(WikisourceMarkupPattern.extraCredit)
        else {
            return nil
        }
        let translator = fields.extractCredits(for: "translator")
        let hasTranslator = fields.containsMarkup(WikisourceMarkupPattern.translatorField)
        guard hasTranslator == (translator != nil) else {
            return nil
        }

        let content = String(source[headerRange.upperBound...])
            .replaceMarkup(WikisourceMarkupPattern.categoryLink, with: "")
            .replaceMarkup(WikisourceMarkupPattern.navigation, with: "").trimmedText
        let footerPattern =
            hasTranslator
            ? WikisourceMarkupPattern.translationFooter : WikisourceMarkupPattern.originalFooter
        guard let footerRange = content.range(of: footerPattern, options: .regularExpression)
        else {
            return nil
        }

        let bodyMarkup = String(content[..<footerRange.lowerBound]).trimmedText
        guard !bodyMarkup.containsMarkup(WikisourceMarkupPattern.unexpectedBodyTemplate) else {
            return nil
        }
        let includedText = bodyMarkup.extractText(between: "<onlyinclude>", and: "</onlyinclude>")
        guard
            includedText != nil
                || !bodyMarkup.containsMarkup(WikisourceMarkupPattern.onlyIncludeMarker)
        else {
            return nil
        }

        self.page = page
        self.author = author
        self.translator = translator
        year =
            (fields.extractHeaderField("year") ?? fields.extractHeaderField("y")
            ?? fields.extractHeaderField("年")).flatMap(Int.init)
        let evidence = String(content[footerRange]).replaceMarkup(
            WikisourceMarkupPattern.templateBrace, with: ""
        )
        .replaceMarkup(WikisourceMarkupPattern.originalLabel, with: "原作 ")
            .replaceMarkup(WikisourceMarkupPattern.translationLabel, with: "，译本 ")
        copyrightNotice = evidence.replacingOccurrences(of: "|", with: " · ")
        body = includedText ?? bodyMarkup
        marked = includedText != nil
        genre = (fields.extractHeaderField("type") ?? "").simplifiedChinese
        collection = (fields.extractHeaderField("from") ?? "").simplifiedChinese
    }

    /// Checks the edition's genre, translation status, and markup before extracting text.
    ///
    /// - Parameter category: The practice category to check.
    /// - Returns: `true` if the edition is a candidate. Its text still needs to pass cleanup.
    func isCandidate(for category: PassageCategory) -> Bool {
        let translated = translator != nil
        let fiction = genre.hasSuffix("小说") || collection.contains("小说集")
        let prose = ["散文", "杂文", "小品文", "随笔"].contains(genre) || collection.contains("小品文")
        switch category {
        case .dailyConversation:
            return !translated && body.containsMarkup(WikisourceMarkupPattern.conversationTopic)
        case .quotation:
            return marked && !translated
        case .classicalProse:
            return marked && !translated && !fiction && !prose
        case .classicalPoetry:
            return !translated && body.hasPrefix("<poem>")
        case .chineseFiction:
            return !translated && fiction
        case .foreignFiction:
            return translated && fiction
        case .chineseProse:
            return !translated && prose
        case .foreignProse:
            return translated && prose
        default:
            return false
        }
    }

    /// Accept only explicit links to numbered subpages of this edition.
    var chapters: [String] {
        let pattern = makeChapterLinkPattern()
        guard let regex = try? NSRegularExpression(pattern: pattern) else {
            return []
        }
        let links = regex.matches(in: body, range: NSRange(body.startIndex..., in: body))
        return Array(
            Set(
                links.compactMap { match -> String? in
                    guard let range = Range(match.range(at: 1), in: body) else {
                        return nil
                    }
                    return page.title + "/" + body[range]
                }))
    }

    /// Selects a passage that fits the requested length, keeping quotations intact.
    ///
    /// - Parameter category: The practice category to search.
    /// - Parameter length: The allowed range of character counts.
    /// - Parameter excluding: Texts already shown or in use.
    /// - Returns: An eligible passage, or `nil` if no unexcluded text fits.
    func selectPassage(
        in category: PassageCategory, length: PassageLengthSelection, excluding: PassageExclusions
    ) -> Passage? {
        guard isCandidate(for: category) else {
            return nil
        }
        if category == .quotation {
            guard let text = body.cleanedText else {
                return nil
            }
            return text.quotations.compactMap {
                Passage(text: $0, category: category, metadata: metadata(), isExcerpt: true)?
                    .selectPassage(for: length, excluding: excluding)
            }.randomElement()
        }
        return makePassage(in: category)?.selectPassage(for: length, excluding: excluding)
    }

    /// Builds a practice passage from the edition or one of its linked chapters.
    ///
    /// - Parameter category: The practice category that determines how to extract the text.
    /// - Parameter chapter: A linked chapter revision, or `nil` to use the edition's own body.
    /// - Returns: A credited passage, or `nil` if the category, chapter, or text is unsuitable.
    func makePassage(in category: PassageCategory, chapter: WikiRevision? = nil) -> Passage? {
        guard category != .quotation, category != .dailyConversation, isCandidate(for: category) else {
            return nil
        }
        let raw: String
        if let chapter {
            guard let chapterText = novelBody(chapter) else {
                return nil
            }
            raw = chapterText
        } else if category == .classicalPoetry {
            guard let poem = body.extractText(between: "<poem>", and: "</poem>"),
                !page.title.containsMarkup(WikisourceMarkupPattern.poemCountInTitle),
                !poem.containsMarkup(WikisourceMarkupPattern.blankLine)
            else {
                return nil
            }
            raw = poem.replaceMarkup(WikisourceMarkupPattern.variantReading, with: "$1")
        } else {
            guard marked || !genre.isEmpty || !collection.isEmpty else {
                return nil
            }
            raw = body.replaceMarkup(WikisourceMarkupPattern.trailingReferenceList, with: "")
        }
        guard let text = raw.cleanedText else {
            return nil
        }
        return Passage(
            text: text, category: category, metadata: metadata(for: chapter),
            isExcerpt: chapter != nil)
    }

    /// Pairs the edition's credits with the revision that supplied the practice text.
    ///
    /// - Parameter chapter: The chapter revision, or `nil` for the edition itself.
    /// - Returns: Source details with links to both revisions when a chapter is supplied.
    func metadata(for chapter: WikiRevision? = nil) -> PassageMetadata {
        let revision = chapter ?? page
        var metadata = PassageMetadata.makeWikisourceMetadata(
            title: revision.title, author: author, translator: translator, year: year,
            url: revision.permalink, copyrightNotice: copyrightNotice)
        if chapter != nil {
            metadata.editionURL = page.permalink
        }
        return metadata
    }

    private func novelBody(_ chapter: WikiRevision) -> String? {
        guard chapter.site == page.site, chapters.contains(chapter.title) else {
            return nil
        }
        let opening = makeChapterOpeningPattern()
        let closing = WikisourceMarkupPattern.chapterClosing
        var text = chapter.source.trimmedText
        if text.hasSuffix("{{\(copyrightNotice)}}") {
            text = String(text.dropLast(copyrightNotice.count + 4)).trimmedText
        }
        guard text.containsMarkup(opening), text.containsMarkup(closing) else {
            return nil
        }
        text = text.replaceMarkup(opening, with: "").replaceMarkup(closing, with: "").trimmedText
        return text.extractText(between: "<onlyinclude>", and: "</onlyinclude>") ?? text
    }

    private func makeChapterLinkPattern() -> String {
        let escapedTitle = NSRegularExpression.escapedPattern(for: page.title)
        return WikisourceMarkupPattern.chapterLinkPrefix + escapedTitle
            + WikisourceMarkupPattern.chapterLinkSuffix
    }

    private func makeChapterOpeningPattern() -> String {
        let escapedTitle = NSRegularExpression.escapedPattern(for: page.title)
        return WikisourceMarkupPattern.chapterOpeningPrefix + escapedTitle
            + WikisourceMarkupPattern.chapterOpeningSuffix
    }
}

nonisolated extension PassageMetadata {
    /// Builds the source credits shared by Wikisource passages and offline previews.
    ///
    /// - Parameter title: The title of the work or chapter.
    /// - Parameter author: The original author's credit.
    /// - Parameter translator: The translator's credit, if any.
    /// - Parameter year: The publication year, if known.
    /// - Parameter url: The permanent link to the source revision.
    /// - Parameter copyrightNotice: The public-domain notice for this edition.
    /// - Returns: Metadata with the edition's credits and the license for contributor edits.
    static func makeWikisourceMetadata(
        title: String, author: String, translator: String? = nil, year: Int? = nil,
        url: URL, copyrightNotice: String
    ) -> PassageMetadata {
        PassageMetadata(
            title: title, author: author, translator: translator,
            publicationDate: year.map {
                DateComponents(year: $0)
            }, url: url,
            license: String(localized: "公有领域（\(copyrightNotice)） · 整理 CC BY-SA 4.0"),
            licenseURL: WikiSite.ccBySA4LicenseURL,
            attribution: String(localized: "中文维基文库贡献者"))
    }
}

nonisolated extension String {
    /// The text without leading or trailing whitespace and newlines.
    var trimmedText: String {
        trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Replaces every match of a wiki markup pattern.
    ///
    /// - Parameter pattern: The regular expression to match.
    /// - Parameter replacement: The replacement template, which may reference captures such as `$1`.
    /// - Returns: The resulting text, unchanged if the pattern has no matches.
    func replaceMarkup(_ pattern: String, with replacement: String) -> String {
        replacingOccurrences(of: pattern, with: replacement, options: .regularExpression)
    }

    /// Checks the text for wiki markup.
    ///
    /// - Parameter pattern: The regular expression to match.
    /// - Returns: `true` if the pattern matches anywhere in the text.
    func containsMarkup(_ pattern: String) -> Bool {
        range(of: pattern, options: .regularExpression) != nil
    }

    /// Combines the primary and optional second credit from a Wikisource header.
    ///
    /// - Parameter key: The base field name, such as `author` or `translator`.
    /// - Returns: Names joined by `、`, or `nil` if the credit cannot be read.
    func extractCredits(for key: String) -> String? {
        let names = [key, key + "2"]
        var credits: [String] = []
        for fieldName in names {
            let marker = WikisourceMarkupPattern.headerFieldPrefix + fieldName + WikisourceMarkupPattern.fieldAssignment
            guard let first = range(of: marker, options: .regularExpression) else {
                continue
            }
            guard self[first.upperBound...].range(of: marker, options: .regularExpression) == nil
            else {
                return nil
            }
            if containsMarkup(marker + WikisourceMarkupPattern.nonemptyFieldValue) {
                guard let name = extractHeaderField(fieldName),
                    !["不詳", "不详", "未知", "？", "?"].contains(name)
                else {
                    return nil
                }
                credits.append(name)
            }
        }
        guard !credits.isEmpty, extractHeaderField(key) != nil else {
            return nil
        }
        return credits.joined(separator: "、")
    }

    /// Reads a plain-text header field by name, ignoring case.
    ///
    /// - Parameter fieldName: The field name without the leading pipe or equals sign.
    /// - Returns: The trimmed value, or `nil` for a missing, blank, or unsupported field.
    func extractHeaderField(_ fieldName: String) -> String? {
        let pattern = WikisourceMarkupPattern.headerFieldPrefix + fieldName
            + WikisourceMarkupPattern.headerFieldValue
        guard let fieldRange = range(of: pattern, options: .regularExpression),
            let rawValue = self[fieldRange].split(separator: "=", omittingEmptySubsequences: false)
                .last
        else {
            return nil
        }
        let fieldValue = String(rawValue).trimmedText
        return fieldValue.isEmpty ? nil : fieldValue
    }

    /// Removes a single pair of tags enclosing the entire string.
    ///
    /// - Parameter openingTag: The exact tag required at the start.
    /// - Parameter closingTag: The exact tag required at the end.
    /// - Returns: The trimmed contents, or `nil` if either tag is missing, misplaced, or repeated.
    func extractText(between openingTag: String, and closingTag: String) -> String? {
        guard hasPrefix(openingTag), hasSuffix(closingTag), ranges(of: openingTag).count == 1,
            ranges(of: closingTag).count == 1
        else {
            return nil
        }
        return String(dropFirst(openingTag.count).dropLast(closingTag.count)).trimmedText
    }

    /// Keep the attribution and the entire quoted utterance together.
    var quotations: [String] {
        let pattern = WikisourceMarkupPattern.attributedQuotation
        guard let regex = try? NSRegularExpression(pattern: pattern) else {
            return []
        }
        return regex.matches(in: self, range: NSRange(startIndex..., in: self)).compactMap {
            guard let range = Range($0.range(at: 1), in: self) else {
                return nil
            }
            return String(self[range])
        }
    }

    /// Practice text with line breaks preserved, or `nil` for empty text or unsupported markup.
    var cleanedText: String? {
        let text = replaceMarkup(WikisourceMarkupPattern.references, with: "")
            .replaceMarkup(WikisourceMarkupPattern.lineBreak, with: "\n").trimmedText
            .replaceMarkup(WikisourceMarkupPattern.underline, with: "$1")
            .replaceMarkup(WikisourceMarkupPattern.doubleColonIndent, with: "")
        guard !text.isEmpty, !text.containsMarkup(WikisourceMarkupPattern.unsupportedMarkup)
        else {
            return nil
        }
        return text
    }
}

nonisolated enum WikisourceMarkupPattern {
    // Dialogue lessons and attributed quotations.
    static let conversationTopic = "問答|應對|對話|會話|通話|问答|应对|对话|会话|通话"
    static let unsupportedConversationMarkup = #"(?i)\{\{|\}\}|<pages"#
    static let attributedQuotation =
        #"(?:^|[。！？\n])\s*((?:[\p{Han}]{1,10}|《[^《》\n]{1,15}》)(?:曰|云)[：:](?:「[^「」“”\n]+[。！？]」|“[^「」“”\n]+[。！？]”))"#

    // Wikipedia lead paragraphs and internal links.
    static let excludedArticleTitle = "列表|消歧|年表|一覽|一览"
    static let excludedArticleTemplate = #"(?i)\{\{\s*(?:disambig|dab\b|消歧|copyvio|侵權|侵权)"#
    static let pipedArticleLink = #"\[\[[^|\[\]:]+\|([^|\[\]]+)\]\]"#
    static let plainArticleLink = #"\[\[([^|\[\]:]+)\]\]"#

    // Header field assignment and the start of a nonempty value.
    static let fieldAssignment = #"\s*="#
    static let nonemptyFieldValue = #"\s*[^|}\s]"#

    // HTML comments can span multiple lines.
    static let htmlComment = "(?s)<!--.*?-->"

    // Allow textquality or edition before the header and one level of nesting inside it.
    static let header =
        #"(?is)^(?:\{\{(?:textquality|edition)[^{}]*\}\}\s*)*\{\{header\s*\|(?:[^{}]|\{\{[^{}]*\}\})*\}\}"#
    static let excludedPageTemplate =
        #"(?i)\{\{\s*(?:not-pd|copyvio|delete|侵權|侵权|版權|版权|disambig)"#

    // Mask nested templates and links so notes cannot supply edition credits.
    static let headerPrefix = #"(?is)^.*?\{\{header\s*\|"#
    static let nestedTemplate = #"\{\{[^{}]*\}\}"#
    static let wikiLink = #"\[\[[^\[\]]*\]\]"#
    static let unsupportedTranslatorField =
        #"(?i)\|\s*(?:译者|譯者|translated|translator1)\s*=\s*[^|}\s]"#

    // Only the first two authors and translators are supported.
    static let extraCredit = #"(?i)\|\s*(?:author|translator)[3-9]\s*=\s*[^|}\s]"#
    static let translatorField = #"(?i)\|\s*translator\d*\s*=\s*[^|}\s]"#

    // Strip category links and navigation before checking the final rights notice.
    static let categoryLink = #"(?i)\[\[(?:category|分類|分类):[^\[\]]+\]\]"#
    static let navigation = #"(?i)\{\{footer\}\}|__TOC__"#

    // Year-based notices must give a death year before 1950.
    private static let publicDomainTemplate =
        #"\{\{(?:PD-old|(?:唐朝|北宋|南宋|宋朝|元朝|明朝|清朝|金朝)作品|Pd/(?:1923|1996)\|(?:1[0-8]\d\d|19[0-4]\d))\}\}"#
    static let originalFooter = "(?i)" + publicDomainTemplate + "$"

    // Translations require separate notices for the original and the translation.
    static let translationFooter =
        "(?i)" + #"\{\{translation license\s*\|\s*original\s*=\s*"# + publicDomainTemplate
        + #"\s*\|\s*translation\s*=\s*"# + publicDomainTemplate + #"\s*\}\}"# + "$"

    // Reject duplicate headers, extra licenses, and malformed onlyinclude tags.
    static let unexpectedBodyTemplate = #"(?i)\{\{\s*(?:translation license|pd|header)"#
    static let onlyIncludeMarker = "(?i)onlyinclude"

    // Convert the license template into a readable attribution.
    static let templateBrace = "[{}]"
    static let originalLabel = #"(?i)translation license\s*\|\s*original\s*=\s*"#
    static let translationLabel = #"(?i)\s*\|\s*translation\s*=\s*"#

    // A count in the title or a blank line in the body can signal multiple poems.
    static let poemCountInTitle = "[二三四五六七八九十0-9]首"
    static let blankLine = #"\n\s*\n"#

    // Capture the first reading in {{另|人家|平沙}} for use in the practice text.
    static let variantReading = #"\{\{另\|([^|{}]+)\|[^{}]+\}\}"#

    // Remove the final reference list together with its optional notes heading.
    static let trailingReferenceList = #"(?i)(?:==[註注][釋释]==\s*)?\{\{reflist\}\}\s*$"#

    // Capture the numbered chapter in both relative and fully qualified links.
    static let chapterLinkPrefix = #"\[\[(?:"#
    static let chapterLinkSuffix =
        #")?/((?:第|卷)?[〇零一二三四五六七八九十百千廿卅兩0-9]+[回章節卷]?)(?=\||\]\])"#

    // The opening template must name this edition and may precede a table of contents.
    static let chapterOpeningPrefix = #"(?i)^\{\{Novel\|"#
    static let chapterOpeningSuffix = #"\|[^{}]*\}\}\s*(?:__TOC__)?"#
    static let chapterClosing = #"(?i)\{\{Novel-f\|[^{}]*\}\}\s*$"#

    // Match |name=value case-insensitively. Stop at a pipe, markup delimiter, or newline.
    static let headerFieldPrefix = #"(?i)\|\s*"#
    static let headerFieldValue = #"\s*=\s*([^|{}<>\[\]\n]+)(?=[|}]|\s*\n)"#

    // Remove inline notes, self-closing <ref> tags, and <references/> placeholders.
    static let references = #"(?is)<ref\b[^>]*?/\s*>|<ref\b[^>]*>.*?</ref\s*>|<references\s*/>"#

    // Preserve line breaks and the text inside underline markup.
    static let lineBreak = #"(?i)<br\s*/?>"#
    static let underline = #"(?i)\{\{ul\|([^{}|]+)\}\}|<u>|</u>"#
    static let doubleColonIndent = #"(?m)^::(?=\S)"#

    // Skip leftover tags, wiki markup, URLs, named entities, and line-level formatting.
    static let unsupportedMarkup =
        #"(?im)[<>{}\[\]]|https?://|'{2,}|__\w+__|^[ \t]*[=*#;:]|&\w+;"#
}
