import Foundation

struct PersonalArticle: Identifiable, Equatable {
    static let capacity = 100
    static let titleLimit = 50
    static let contentLimit = 10_000

    let id: Int64
    let title: String
    let content: String
    let characterCount: Int

    init(id: Int64, title: String, content: String) {
        self.id = id
        self.title = title
        self.content = content
        characterCount = content.count
    }

    enum SortOrder: CaseIterable {
        case pinyin, shortestFirst, longestFirst
    }

    enum SaveError: Error {
        case invalidText, full, missing
    }

    /// Count extended grapheme clusters, including spaces and line breaks in the saved text.
    static func isValid(title: String, content: String) -> Bool {
        !title.allSatisfy(\.isWhitespace) && !content.allSatisfy(\.isWhitespace)
            && !title.contains(where: \.isNewline)
            && !title.utf8.contains(0) && !content.utf8.contains(0)
            && title.count <= titleLimit && content.count <= contentLimit
    }

    /// Search both fields and use Chinese collation regardless of the macOS display language.
    static func results(in articles: [Self], query: String, order: SortOrder) -> [Self] {
        let search = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let matches = articles.filter {
            search.isEmpty || $0.title.localizedCaseInsensitiveContains(search)
                || $0.content.localizedCaseInsensitiveContains(search)
        }
        let locale = Locale(identifier: "zh-Hans-u-co-pinyin")
        return matches.sorted { lhs, rhs in
            if order != .pinyin, lhs.characterCount != rhs.characterCount {
                return order == .shortestFirst
                    ? lhs.characterCount < rhs.characterCount
                    : lhs.characterCount > rhs.characterCount
            }
            let comparison = lhs.title.compare(
                rhs.title, options: [.caseInsensitive, .numeric], locale: locale)
            return comparison == .orderedSame ? lhs.id < rhs.id : comparison == .orderedAscending
        }
    }
}
