import Foundation
import SQLite3

extension PracticeStore {
    /// Loads the bounded library for local search and preview.
    func personalArticles() throws -> [PersonalArticle] {
        var articles: [PersonalArticle] = []
        try withStatement("SELECT id, title, content FROM personal_article") { statement in
            while try step(statement) {
                articles.append(
                    PersonalArticle(
                        id: sqlite3_column_int64(statement, 0),
                        title: String(cString: sqlite3_column_text(statement, 1)),
                        content: String(cString: sqlite3_column_text(statement, 2))))
            }
        }
        return articles
    }

    /// Inserts a new article or updates an existing one. Check capacity in the insert itself
    /// so two writers cannot claim the last slot, and a full library still allows edits.
    func saveArticle(id: Int64? = nil, title: String, content: String) throws -> PersonalArticle {
        let title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard PersonalArticle.isValid(title: title, content: content) else {
            throw PersonalArticle.SaveError.invalidText
        }
        let insert = """
            INSERT INTO personal_article (title, content)
            SELECT ?1, ?2 WHERE (SELECT count(*) FROM personal_article) < ?3 RETURNING id
            """
        let update =
            "UPDATE personal_article SET title = ?1, content = ?2 WHERE id = ?3 RETURNING id"
        var savedID: Int64?
        try withStatement(id == nil ? insert : update) { statement in
            try check(sqlite3_bind_text(statement, 1, title, -1, Self.transient))
            try check(sqlite3_bind_text(statement, 2, content, -1, Self.transient))
            try check(sqlite3_bind_int64(statement, 3, id ?? Int64(PersonalArticle.capacity)))
            while try step(statement) { savedID = sqlite3_column_int64(statement, 0) }
        }
        guard let savedID else {
            throw id == nil ? PersonalArticle.SaveError.full : PersonalArticle.SaveError.missing
        }
        return PersonalArticle(id: savedID, title: title, content: content)
    }

    /// Deletes only the selected article, leaving duplicate titles untouched.
    func deleteArticle(id: Int64) throws {
        try withStatement("DELETE FROM personal_article WHERE id = ?") { statement in
            try check(sqlite3_bind_int64(statement, 1, id))
            try step(statement)
        }
    }
}
