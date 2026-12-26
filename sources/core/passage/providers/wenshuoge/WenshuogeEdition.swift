import Foundation

nonisolated extension WenshuogeBook {
    private static let chapterFile = #"(?<=href=")Chapter[0-9]+\.html(?=")"#
    private static let heading = #"(?<=<h1>)[^<>]+(?=</h1>)"#
    private static let nonBody = #"^(?:序|前言|后记|自序|凡例|目录|附录|题记|版权|跋|校记)|注释|译文"#
    private static let paragraph = #"(?s)<p>.*?</p>"#
    private static let editorial = #"[<>&①-⑳□【】\[\]]|^\s*(注|按)[：:]"#
    private static let exchange = #"“([^“”\n]+？)”[\p{Han}]{1,10}(?:道|说|答|曰)：“([^“”\n]+[。！])”"#
    private static let everyday = #"吃|喝|住|饭|菜|茶|酒|买|卖|钱|价|客店|去哪|回家|坐车|坐船|赶路|明天|几时"#

    /// Checks the edition against the catalog before reading any chapter.
    ///
    /// - Parameters:
    ///   - manifest: OPF package metadata from the EPUB.
    ///   - notice: Rights page from this same archive.
    /// - Returns: Declared body documents, or none for an unverified edition.
    func chapters(manifest: String, notice: String) -> [String] {
        guard manifest.contains("<dc:title>\(title)</dc:title>"),
            manifest.contains("<dc:creator>\(author)</dc:creator>"),
            manifest.ranges(of: "<dc:creator>").count == 1,
            manifest.contains("<dc:publisher>文硕阁</dc:publisher>"),
            manifest.contains(">https://wenshuoge.com/book/\(id)/</dc:identifier>"),
            !manifest.containsMarkup(#"译者|现代译|白话译|版权归|禁止转载"#),
            notice.contains("本书属于公版书"), notice.contains("复制、赠送或改编"),
            !notice.containsMarkup("不得改编|禁止转载|保留所有权利")
        else {
            return []
        }
        return manifest.matches(of: Self.chapterFile)
    }

    /// Selects text from one approved document without joining across annotations.
    ///
    /// - Parameters:
    ///   - archive: Book downloaded at the catalog revision.
    ///   - url: Permanent link to this EPUB.
    ///   - category: Requested genre or structured text type.
    ///   - length: Character range after cleanup.
    ///   - excluding: Selections already in use.
    /// - Returns: A credited passage, or nil for an unsuitable edition.
    /// - Throws: A cancellation error if the picker has moved on.
    func select(
        in archive: EPUBArchive, url: URL, category: PassageCategory,
        length: PassageLengthSelection, excluding: PassageExclusions
    ) throws -> Passage? {
        guard let manifest = archive.text("OEBPS/book.opf"),
            let notice = archive.text("OEBPS/notices.html")
        else {
            return nil
        }
        for file in chapters(manifest: manifest, notice: notice).shuffled() {
            try Task.checkCancellation()
            guard let html = archive.text("OEBPS/" + file),
                let heading = html.matches(of: Self.heading).first,
                !heading.containsMarkup(Self.nonBody)
            else {
                continue
            }
            let metadata = PassageMetadata(
                title: title + " · " + heading, author: author, translator: nil,
                publicationDate: nil,
                url: url, license: "明清原作 · 电子版许可见书内制作说明", licenseURL: url,
                attribution: "文硕阁",
                editionURL: Self.repository.edition(revision).appending(path: "README.md"))
            for text in selections(in: html, category: category).shuffled() {
                if let match = Passage(
                    text: text, category: category, metadata: metadata, isExcerpt: true)?
                    .selectPassage(for: length, excluding: excluding)
                {
                    return match
                }
            }
        }
        return nil
    }

    /// Extracts contiguous prose, attributed quotations or complete everyday exchanges.
    ///
    /// - Parameters:
    ///   - html: One chapter body.
    ///   - category: Type of selection to extract.
    /// - Returns: Practice candidates without headings, notes or speaker labels.
    func selections(in html: String, category: PassageCategory) -> [String] {
        let paragraphs = html.matches(of: Self.paragraph).map {
            let text = String($0.dropFirst(3).dropLast(4)).trimmedText
            return text.containsMarkup(Self.editorial) ? "" : text
        }
        switch category {
        case genre:
            return paragraphs.split(separator: "").map { $0.joined(separator: "\n") }
        case .quotation:
            return paragraphs.flatMap(\.quotations)
        case .dailyConversation where genre == .chineseFiction:
            return paragraphs.flatMap { $0.matches(of: Self.exchange) }
                .filter { $0.containsMarkup(Self.everyday) }
                .map { $0.replaceMarkup(Self.exchange, with: "“$1”\n“$2”") }
        default:
            return []
        }
    }
}
nonisolated

    extension String
{
    fileprivate func matches(of pattern: String) -> [String] {
        guard let regex = try? NSRegularExpression(pattern: pattern) else {
            return []
        }
        return regex.matches(in: self, range: NSRange(startIndex..., in: self)).compactMap {
            guard let range = Range($0.range, in: self) else {
                return nil
            }
            return String(self[range])
        }
    }
}
