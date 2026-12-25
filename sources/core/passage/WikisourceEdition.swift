import Foundation

/// Only interpret a single header, an explicit body and a recognized rights footer.
struct WikisourceEdition {
    let page: WikiRevision
    let author: String
    let year: Int?
    let copyrightNotice: String
    let body: String

    init?(_ page: WikiRevision) {
        // Strip HTML comments, including those that span multiple lines.
        let source = page.source.replaceMarkup("(?s)<!--.*?-->", with: "").trimmedText
        // Allow textquality or edition before the header and one level of nesting inside it.
        let headerPattern =
            #"(?is)^(?:\{\{(?:textquality|edition)[^{}]*\}\}\s*)*\{\{header\s*\|(?:[^{}]|\{\{[^{}]*\}\})*\}\}"#
        guard page.site == .wikisource,
            let headerRange = source.range(of: headerPattern, options: .regularExpression)
        else { return nil }
        let headerText = String(source[headerRange])
        guard let author = headerText.extractHeaderField("author"),
            headerText.extractHeaderField("translator") == nil
        else { return nil }

        // Remove category links and the footer template before checking the rights notice.
        let content = String(source[headerRange.upperBound...])
            .replaceMarkup(#"(?i)\[\[(?:category|分類|分类):[^\[\]]+\]\]"#, with: "")
            .replaceMarkup(#"(?i)\{\{footer\}\}"#, with: "").trimmedText
        // The page must end with PD-old or a recognized dynasty template such as {{唐朝作品}}.
        guard
            let footerRange = content.range(
                of: #"(?i)\{\{(?:PD-old|(?:唐朝|北宋|南宋|宋朝|元朝|明朝|清朝|金朝)作品)\}\}$"#,
                options: .regularExpression)
        else { return nil }
        let bodyMarkup = String(content[..<footerRange.lowerBound]).trimmedText
        guard
            let includedText = bodyMarkup.extractText(
                between: "<onlyinclude>", and: "</onlyinclude>")
        else { return nil }
        self.page = page
        self.author = author
        year = headerText.extractHeaderField("year").flatMap(Int.init)
        copyrightNotice = String(content[footerRange]).replaceMarkup("[{}]", with: "")
        body = includedText
    }

    func makePassage(in category: PassageCategory) -> Passage? {
        guard let text = body.cleanedText else { return nil }
        let metadata = PassageMetadata.makeWikisourceMetadata(
            title: page.title, author: author, year: year, url: page.permalink,
            copyrightNotice: copyrightNotice)
        return Passage(text: text, category: category, metadata: metadata)
    }
}

extension PassageMetadata {
    static let ccBySA4LicenseURL = URL(
        string: "https://creativecommons.org/licenses/by-sa/4.0/deed.zh-hans")

    static func makeWikisourceMetadata(
        title: String, author: String, year: Int? = nil, url: URL, copyrightNotice: String
    ) -> PassageMetadata {
        PassageMetadata(
            title: title, author: author, translator: nil,
            publicationDate: year.map { DateComponents(year: $0) }, url: url,
            license: String(localized: "公有领域（\(copyrightNotice)） · 整理 CC BY-SA 4.0"),
            licenseURL: ccBySA4LicenseURL,
            attribution: String(localized: "中文维基文库贡献者"))
    }
}

nonisolated extension String {
    var trimmedText: String { trimmingCharacters(in: .whitespacesAndNewlines) }

    func replaceMarkup(_ pattern: String, with replacement: String) -> String {
        replacingOccurrences(of: pattern, with: replacement, options: .regularExpression)
    }

    func extractHeaderField(_ fieldName: String) -> String? {
        // Match |name=value case-insensitively. Stop at a pipe, markup delimiter, or newline.
        let pattern = #"(?i)\|\s*"# + fieldName + #"\s*=\s*([^|{}<>\[\]\n]+)"#
        guard let fieldRange = range(of: pattern, options: .regularExpression),
            let rawValue = self[fieldRange].split(separator: "=", omittingEmptySubsequences: false)
                .last
        else { return nil }
        let fieldValue = String(rawValue).trimmedText
        return fieldValue.isEmpty ? nil : fieldValue
    }

    func extractText(between openingTag: String, and closingTag: String) -> String? {
        guard hasPrefix(openingTag), hasSuffix(closingTag), ranges(of: openingTag).count == 1,
            ranges(of: closingTag).count == 1
        else { return nil }
        return String(dropFirst(openingTag.count).dropLast(closingTag.count)).trimmedText
    }

    var cleanedText: String? {
        // Remove inline notes, self-closing <ref> tags, and <references/> placeholders.
        // Convert <br> and <br/> to newlines to preserve line breaks in the practice text.
        let text = replaceMarkup(
            #"(?is)<ref\b[^>]*?/\s*>|<ref\b[^>]*>.*?</ref\s*>|<references\s*/>"#, with: ""
        )
        .replaceMarkup(#"(?i)<br\s*/?>"#, with: "\n").trimmedText
        // Skip text with leftover tags, wiki markup, URLs, or named HTML entities.
        // Check each line for heading, list, and indentation markers.
        let unsupportedMarkupPattern =
            #"(?im)[<>{}\[\]]|https?://|'{2,}|__\w+__|^[ \t]*[=*#;:]|&\w+;"#
        guard !text.isEmpty,
            text.range(of: unsupportedMarkupPattern, options: .regularExpression) == nil
        else { return nil }
        return text
    }
}
