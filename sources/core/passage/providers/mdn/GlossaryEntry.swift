import Foundation

/// An MDN technology definition tied to the revision of the Chinese translation.
nonisolated struct GlossaryEntry {
    private static let repository = GitHubRepository(name: "mdn/translated-content")
    private static let root = "files/zh-cn/glossary"
    private static let license = "https://creativecommons.org/licenses/by-sa/2.5/"
    private static let link = #"\[([^\[\]]+)\]\([^)]+\)"#
    private static let glossary = #"\{\{[Gg]lossary\("[^"]+",\s*"([^"]+)"\)\}\}"#
    private static let simpleGlossary = #"\{\{[Gg]lossary\("([^"]+)"\)\}\}"#
    private static let unsupported = #"[<>{}\[\]#*|]|https?://|版权所有|禁止转载"#
    let directory: String
    let revision: String

    /// Checks the prose license and reads the Chinese glossary at that same revision.
    ///
    /// - Parameter download: GitHub API transport.
    /// - Returns: Topic directories, or none if the translation license is unconfirmed.
    /// - Throws: Transport or decoding errors, including a possibly truncated listing.
    static func discover(using download: GitHubRepository.Download) async throws -> [Self] {
        let tree = try await repository.fetchTree(using: download)
        guard let notice = tree.tree.first(where: { $0.path == "LICENSE.md" }) else {
            return []
        }
        let data = try await repository.fetchBlob(notice.sha, using: download)
        let text = String(decoding: data, as: UTF8.self)
        guard text.contains("All prose content is available under\n([CC-BY-SA 2.5](\(license)))"),
            let folders: [GitHubRepository.Entry] = try await repository.fetchContents(
                root, at: tree.sha, using: download)
        else {
            return []
        }
        guard folders.count < 1000 else {
            throw URLError(.cannotParseResponse)
        }
        return folders.filter { $0.type == "dir" && $0.path.hasPrefix(root + "/") }
            .map { Self(directory: $0.path, revision: tree.sha) }
    }

    /// Reads one topic without downloading the whole glossary.
    ///
    /// - Parameter download: GitHub API transport.
    /// - Returns: Standalone explanatory paragraphs with contributor credits.
    /// - Throws: A transport or decoding error.
    func fetchDefinitions(using download: GitHubRepository.Download) async throws -> [Passage] {
        struct Document: Decodable {
            let path: String
            let encoding: String
            let content: String
        }
        let path = directory + "/index.md"
        guard
            let file: Document = try await Self.repository.fetchContents(
                path, at: revision, using: download),
            file.path == path, file.encoding == "base64",
            let data = Data(base64Encoded: file.content, options: .ignoreUnknownCharacters),
            let markdown = String(data: data, encoding: .utf8)
        else {
            return []
        }
        return extractParagraphs(from: markdown)
    }

    /// Accepts introductory prose only for the requested translated topic.
    ///
    /// - Parameter markdown: MDN document with original revision and slug.
    /// - Returns: Independent paragraphs without headings, code blocks or navigation.
    func extractParagraphs(from markdown: String) -> [Passage] {
        let sections = markdown.components(separatedBy: "\n---\n")
        let header = sections[0].components(separatedBy: "\n")
        guard sections.count == 2, header.first == "---",
            sections[0].containsMarkup(#"(?m)^  sourceCommit: [0-9a-f]{40}$"#),
            let title = header.first(where: { $0.hasPrefix("title: ") })?.dropFirst(7),
            !title.isEmpty,
            let slug = header.first(where: { $0.hasPrefix("slug: Glossary/") })?.dropFirst(6),
            "files/zh-cn/" + slug.lowercased() == directory,
            !markdown.containsMarkup("(?i)copyright|保留所有权利|另行授权")
        else {
            return []
        }
        let edition = Self.repository.makeEditionURL(at: revision)
        let metadata = PassageMetadata(
            title: String(title), author: "MDN 贡献者", translator: "MDN 中文社区", publicationDate: nil,
            url: edition.appending(path: directory + "/index.md"),
            license: "CC BY-SA 2.5", licenseURL: URL(string: Self.license),
            attribution: "MDN Web Docs",
            editionURL: edition.appending(path: "LICENSE.md"))
        let introduction = sections[1].trimmedText.components(separatedBy: "\n#")[0]
        return introduction.components(separatedBy: "\n\n").compactMap { paragraph in
            let text = paragraph.replaceMarkup(Self.link, with: "$1")
                .replaceMarkup(Self.glossary, with: "$1")
                .replaceMarkup(Self.simpleGlossary, with: "$1")
                .replacingOccurrences(of: "**", with: "")
                .replacingOccurrences(of: "\u{60}", with: "").trimmedText
            guard text.hasSuffix("。"), text.localizedCaseInsensitiveContains(String(title)),
                !text.contains("\n"), !text.hasPrefix("-"), !text.containsMarkup(Self.unsupported)
            else {
                return nil
            }
            return Passage(text: text, category: .encyclopedia, metadata: metadata, isExcerpt: true)
        }
    }
}
