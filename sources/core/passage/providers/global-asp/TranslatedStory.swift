import Foundation

/// Chinese translations in Global ASP. The Chinese directory supplies the per-story
/// license URL, and the story itself supplies the original and translation credits.
nonisolated struct TranslatedStory {
    static let repository = GitHubRepository(name: "global-asp/global-asp")
    private static let approvedLicenses = [
        "https://creativecommons.org/licenses/by/3.0/",
        "https://creativecommons.org/licenses/by/4.0/",
    ]

    let file: GitHubRepository.Entry
    let revision: String
    let license: String

    // Prioritize memoir and biography cues without excluding new or unfamiliar titles.
    var proseHint: Int {
        file.path.containsMarkup("我|家|亲|父|母|奶奶|爷爷|那天|那一|回忆|：") ? 1 : 0
    }

    /// Reads only the Chinese index and directory metadata, without downloading the stories.
    ///
    /// - Parameter download: GitHub API transport.
    /// - Returns: Chinese files explicitly listed under an attribution license.
    /// - Throws: Network or decoding errors.
    static func discover(using download: GitHubRepository.Download) async throws -> [Self] {
        let tree = try await repository.fetchTree(recursive: true, using: download)
        guard let index = tree.tree.first(where: { $0.path == "zh/README.md" }) else {
            return []
        }
        let data = try await repository.fetchBlob(index.sha, using: download)
        let rows = String(decoding: data, as: UTF8.self).split(whereSeparator: \.isNewline)
        var licenses: [String: String] = [:]
        for row in rows {
            let columns = row.components(separatedBy: " | ")
            guard columns.count == 4,
                let license = approvedLicenses.first(where: {
                    columns[3].trimmedText == "[CC-BY](\($0))"
                })
            else {
                continue
            }
            licenses["zh/\(columns[0])_\(columns[1]).md"] = license
        }
        return tree.tree.compactMap { file in
            guard let license = licenses[file.path], file.type == "blob" else {
                return nil
            }
            return Self(file: file, revision: tree.sha, license: license)
        }
    }

    /// Uses the story's own narrator and content to classify the text after download.
    /// First-person accounts of daily life and dated biographies are narrative prose.
    ///
    /// - Parameter markdown: The revision identified by the index.
    /// - Returns: A credited translation, or nil for ambiguous text, rights or authorship.
    func passage(from markdown: String) -> Passage? {
        var sections = markdown.components(separatedBy: "\n##\n").map(\.trimmedText)
        guard sections.count >= 3, sections[0].hasPrefix("# ") else {
            return nil
        }
        let title = String(sections.removeFirst().dropFirst(2))
        let credits = sections.removeLast().components(separatedBy: "\n")
        func credit(_ key: String) -> String? {
            let prefix = "* \(key): "
            let matches = credits.filter { $0.hasPrefix(prefix) }
            guard matches.count == 1, let line = matches.first else {
                return nil
            }
            let value = String(line.dropFirst(prefix.count)).trimmedText
            return value.isEmpty ? nil : value
        }
        guard file.path.hasSuffix("_\(title).md"), credit("License") == "[CC-BY]",
            credit("Language") == "zh", let author = credit("Text"),
            let translator = credit("Translation"), Self.approvedLicenses.contains(license)
        else {
            return nil
        }
        let text = sections.joined(separator: "\n")
        guard !text.containsMarkup(#"[<>#*\[\]]|https?://"#), text.containsMarkup(#"\p{Han}"#)
        else {
            return nil
        }
        let narrative =
            text.containsMarkup(#"\d{4}年.{0,15}(?:出生|去世|逝世)"#)
            || (sections.filter { $0.replaceMarkup("“[^”]*”", with: "").contains("我") }.count
                > sections.count / 2
                && !text.hasPrefix("从前") && !author.lowercased().contains("folktale"))
        guard narrative || text.containsMarkup("从前|故事|有一天|一天|后来|那天|有一|终于|突然|妈妈|爸爸") else {
            return nil
        }
        let category: PassageCategory = narrative ? .foreignProse : .foreignFiction
        let editionURL = Self.repository.makeEditionURL(at: revision)
        let metadata = PassageMetadata(
            title: title, author: author, translator: translator, publicationDate: nil,
            url: editionURL.appending(path: file.path),
            license: license.contains("/3.0/") ? "CC BY 3.0" : "CC BY 4.0",
            licenseURL: URL(string: license), attribution: "Global ASP · African Storybook",
            editionURL: editionURL.appending(path: "zh/README.md"))
        return Passage(text: text, category: category, metadata: metadata)
    }
}
