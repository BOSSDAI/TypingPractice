import Foundation

/// The contents and provenance of one downloaded Chinese Poetry volume.
nonisolated struct ChinesePoetryEdition {
    private let volume: ChinesePoetrySource.VolumeReference
    private let volumeData: Data

    /// Pairs a volume's JSON with the revision that supplies its credits and license.
    ///
    /// - Parameter volume: The reference returned by source discovery.
    /// - Parameter volumeData: The bytes fetched for that reference.
    init(volume: ChinesePoetrySource.VolumeReference, volumeData: Data) {
        self.volume = volume
        self.volumeData = volumeData
    }

    /// Checks individual works in random order without joining poems or chapters.
    ///
    /// - Parameter length: Character range after simplification and line cleanup.
    /// - Parameter exclusions: Text already in use or previewed.
    /// - Returns: A whole poem or a continuous selection from one chapter, or nil if none fits.
    /// - Throws: A decoding error for invalid JSON or a cancellation error.
    @concurrent
    func selectPassage(
        for length: PassageLengthSelection, excluding exclusions: PassageExclusions
    ) async throws -> Passage? {
        try Task.checkCancellation()
        let json = try JSONSerialization.jsonObject(with: volumeData)
        let records: [[String: Any]]
        if let chapter = json as? [String: Any] {
            records = [chapter]
        } else if let collection = json as? [[String: Any]] {
            records = collection
        } else {
            return nil
        }

        for record in records.shuffled() {
            try Task.checkCancellation()
            if let passage = makePassage(from: record)?.selectPassage(
                for: length, excluding: exclusions)
            {
                return passage
            }
        }
        return nil
    }

    // Only original-text fields documented by the collection are eligible. Translations
    // and annotated editions cannot inherit the ancient work's public-domain status.
    private func makePassage(from record: [String: Any]) -> Passage? {
        guard let paragraphs = record["paragraphs"] as? [String], !paragraphs.isEmpty,
            paragraphs.allSatisfy({
                $0.range(of: Self.bodyLine, options: .regularExpression) != nil
            })
        else {
            return nil
        }
        let title: String
        let author: String?
        let collection: String
        switch volume.category {
        case .classicalPoetry:
            guard Set(record.keys).isSubset(of: Self.poemFields),
                let volumeName = record["volume"] as? String,
                volumeName.range(of: Self.volumeNamePattern, options: .regularExpression) != nil,
                let poet = record["author"] as? String, Self.isName(poet),
                !["佚名", "無名氏", "不詳"].contains(poet),
                let poemTitle = record["title"] as? String, Self.isName(poemTitle)
            else {
                return nil
            }
            collection = "御定全唐詩·\(volumeName)"
            title = poemTitle
            author = poet
        case .classicalProse:
            guard let bookTitle = volume.bookTitle, record.keys.count == 2,
                let chapterTitle = record["chapter"] as? String,
                Self.isName(chapterTitle)
            else {
                return nil
            }
            collection = "四书五经"
            title =
                chapterTitle.simplifiedChinese == bookTitle
                ? bookTitle : "\(bookTitle)·\(chapterTitle)"
            author = nil
        default:
            return nil
        }

        let metadata = PassageMetadata(
            title: title, author: author, translator: nil, publicationDate: nil,
            url: volume.sourceURL,
            license: "古籍原文属公有领域 · 整理版 MIT © 2016 JackeyGao",
            licenseURL: volume.licenseURL, attribution: "Chinese Poetry · \(collection)")
        return Passage(
            text: paragraphs.joined(separator: "\n"), category: volume.category, metadata: metadata,
            isExcerpt: volume.category == .classicalProse)
    }

    private static let poemFields: Set<String> = [
        "title", "author", "volume", "no#", "paragraphs", "biography", "notes",
    ]
    private static let volumeNamePattern = #"^卷[一二三四五六七八九十百]+$"#
    private static let bodyLine = #"^「?『?《?\p{Han}[\p{Han}，。！？；：、「」『』《》]*[。！？」』]$"#
    private static let namePattern = #"^\p{Han}+$"#

    private static func isName(_ value: String) -> Bool {
        value.range(of: namePattern, options: .regularExpression) != nil
            && !value.contains("譯") && !value.contains("译")
    }
}
