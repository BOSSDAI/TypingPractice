import Foundation
import Testing

@testable import TypingPractice

@MainActor
struct PersonalArticleTests {
    @Test("A full library accepts edits and frees a slot on deletion")
    func capacity() throws {
        let store = try PracticeStore(path: ":memory:")
        let first = try store.saveArticle(title: "重复", content: "旧")
        for _ in 1..<100 {
            _ = try store.saveArticle(title: "重复", content: "另一篇")
        }

        #expect(throws: PersonalArticle.SaveError.full) {
            try store.saveArticle(title: "超限", content: "新")
        }
        let changed = try store.saveArticle(id: first.id, title: "修改", content: "新")
        #expect(changed.id == first.id)
        try store.deleteArticle(id: first.id)
        _ = try store.saveArticle(title: "补充", content: "新")

        let rows = try store.personalArticles()
        #expect(rows.count == 100)
        #expect(rows.count { $0.title == "重复" } == 99)
    }

    @Test("Title and content limits count Swift characters and reject blank input")
    func limits() throws {
        let store = try PracticeStore(path: ":memory:")
        let title = String(repeating: "𠮷", count: 50)
        let text = String(repeating: "葛\u{E0100}", count: 10_000)

        let saved = try store.saveArticle(title: title, content: text)

        #expect(saved.characterCount == 10_000)
        #expect(throws: PersonalArticle.SaveError.invalidText) {
            try store.saveArticle(title: title + "字", content: "好")
        }
        #expect(throws: PersonalArticle.SaveError.invalidText) {
            try store.saveArticle(id: saved.id, title: title, content: text + "字")
        }
        #expect(!PersonalArticle.isValid(title: " ", content: "好"))
        #expect(!PersonalArticle.isValid(title: "题", content: "\n "))
        #expect(try store.personalArticles() == [saved])
    }

    @Test("Articles survive reopening and support pinyin, length and body search")
    func searchAndSort() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: url) }
        let store = try PracticeStore(path: url.path)
        let last = try store.saveArticle(title: "中国", content: "繁體\n字")
        let first = try store.saveArticle(title: "阿里", content: "Hello")
        let middle = try store.saveArticle(title: "北京", content: "中国")
        let rows = try PracticeStore(path: url.path).personalArticles()

        let sorted = PersonalArticle.results(in: rows, query: "", order: .pinyin)

        #expect(sorted == [first, middle, last])
        #expect(
            PersonalArticle.results(in: rows, query: "中国", order: .shortestFirst) == [middle, last])
        #expect(
            PersonalArticle.results(in: rows, query: "", order: .longestFirst) == [
                first, last, middle,
            ])
        #expect(PersonalArticle.results(in: rows, query: "hello", order: .pinyin) == [first])
    }
}
