import Foundation
import Observation

/// Keeps selection and search state when the user returns from practice.
@Observable
final class PersonalLibrary {
    private let open: () throws -> PracticeStore
    private(set) var articles: [PersonalArticle] = []
    private(set) var loaded = false
    var query = ""
    var order = PersonalArticle.SortOrder.pinyin
    var selection: Int64?

    var results: [PersonalArticle] {
        PersonalArticle.results(in: articles, query: query, order: order)
    }

    init(open: @escaping () throws -> PracticeStore) {
        self.open = open
    }

    /// Reads the library on its first visit, allowing retries after a failed open.
    func load() throws {
        guard !loaded else { return }
        articles = try open().personalArticles()
        selection = results.first?.id
        loaded = true
    }

    /// Selects the saved article, clearing a search only if it would hide that article.
    func save(original: PersonalArticle?, title: String, content: String) throws {
        let saved = try open().saveArticle(id: original?.id, title: title, content: content)
        articles.removeAll { $0.id == saved.id }
        articles.append(saved)
        if !results.contains(where: { $0.id == saved.id }) { query = "" }
        selection = saved.id
    }

    /// Updates the list only after the database accepts the deletion.
    func delete(_ article: PersonalArticle) throws {
        try open().deleteArticle(id: article.id)
        articles.removeAll { $0.id == article.id }
        selection = results.first?.id
    }
}
