import Foundation

/// Directory evidence for a historical Chinese original. A listing alone is not enough
/// to use its contents. The downloaded EPUB must still agree with these credits.
nonisolated struct WenshuogeBook {
    static let repository = GitHubRepository(name: "zhpelo/wenshuoge")
    let id: String
    let title: String
    let author: String
    let genre: PassageCategory
    let revision: String
    let hasDialogue: Bool

    private static let columns = "编号,书名,副标题,作者,译者,简介,总字数"
    private static let dynasty = #"明代|清代|明末|清初|明朝|清朝|明清"#
    private static let uncertain = #"另说|存疑|不详|托名|伪托|改编|校注|译注|民国|[12][90]\d\d年|现代整理"#

    /// Lists eligible books from the current Git tree, retaining no catalog descriptions.
    ///
    /// - Parameter download: GitHub transport for the root and its CSV file.
    /// - Returns: Distinct original works with explicit genre, period and author evidence.
    /// - Throws: Transport, decoding or cancellation errors.
    static func discover(using download: GitHubRepository.Download) async throws -> [Self] {
        let tree = try await repository.fetchTree("main", using: download)
        guard
            let entry = tree.tree.first(where: { $0.path == "文硕阁公版书目录.csv" && $0.type == "blob" }),
            let size = entry.size, size <= 24_000_000
        else {
            throw URLError(.cannotParseResponse)
        }
        let data = try await repository.fetchBlob(entry.sha, using: download)
        return try parse(data, revision: tree.sha)
    }

    /// Skips ambiguous CSV records rather than joining fields across books.
    ///
    /// - Parameters:
    ///   - data: UTF-8 directory at the given revision.
    ///   - revision: Tree ID for subsequent EPUB reads and links.
    /// - Returns: A single entry per title and author.
    /// - Throws: A cancellation error or a URL error for an unknown schema.
    static func parse(_ data: Data, revision: String) throws -> [Self] {
        let lines = data.split(separator: 10)
        guard let header = lines.first,
            String(decoding: header, as: UTF8.self).trimmedText == columns
        else {
            throw URLError(.cannotParseResponse)
        }
        var seen: Set<String> = []
        var books: [Self] = []
        for line in lines.dropFirst() {
            try Task.checkCancellation()
            // Only unquoted seven-column records are unambiguous in this export.
            guard !line.contains(34) else {
                continue
            }
            let fields = line.split(separator: 44, omittingEmptySubsequences: false)
            guard fields.count == 7, let id = Int(String(decoding: fields[0], as: UTF8.self)),
                id > 0,
                let count = Int(String(decoding: fields[6], as: UTF8.self).trimmedText),
                count >= 12_000,
                fields[4].isEmpty || fields[4].elementsEqual("NULL".utf8)
            else {
                continue
            }
            let summary = String(decoding: fields[5].prefix(320), as: UTF8.self)
            let genre: PassageCategory
            if summary.contains("小说") {
                genre = .chineseFiction
            } else if summary.contains("散文") || summary.contains("随笔") {
                genre = .chineseProse
            } else {
                continue
            }
            let title = String(decoding: fields[1], as: UTF8.self)
            let author = String(decoding: fields[3], as: UTF8.self)
            guard !title.isEmpty, author.containsMarkup(#"^\p{Han}{2,6}$"#), author != "佚名",
                summary.contains(author), summary.containsMarkup(dynasty),
                !summary.containsMarkup(uncertain),
                seen.insert(title + "/" + author).inserted
            else {
                continue
            }
            books.append(
                Self(
                    id: String(id), title: title, author: author, genre: genre,
                    revision: revision,
                    hasDialogue: summary.contains("白话") || summary.contains("章回")))
        }
        return books
    }

    /// Resolves the file by location and title in the original tree, ignoring missing editions.
    ///
    /// - Parameter download: GitHub transport for the book directory and EPUB blob.
    /// - Returns: The archive and its source URL, or nil for a missing or unsupported edition.
    /// - Throws: Network or decoding errors.
    func fetch(using download: GitHubRepository.Download) async throws -> (EPUBArchive, URL)? {
        let folder = "ebookfiles/\(id)"
        guard
            let entries: [GitHubRepository.Entry] = try await Self.repository.fetchContents(
                folder, at: revision, using: download),
            let file = entries.first(where: {
                $0.type == "file" && $0.path == "\(folder)/文硕阁_\(title).epub"
            }),
            let size = file.size, size <= 12_000_000,
            let archive = EPUBArchive(
                try await Self.repository.fetchBlob(file.sha, using: download))
        else {
            return nil
        }
        return (archive, Self.repository.makeEditionURL(at: revision).appending(path: file.path))
    }
}
