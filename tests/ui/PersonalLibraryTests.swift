import Testing

@testable import TypingPractice

@MainActor
struct PersonalLibraryTests {
    @Test("A saved article stays selected when an edit no longer matches the search")
    func editAndDelete() throws {
        let store = try PracticeStore(path: ":memory:")
        let library = PersonalLibrary { store }
        try library.load()
        try library.save(original: nil, title: "晨光", content: "窗外的阳光")
        let article = try #require(library.results.first)
        library.query = "窗外"

        try library.save(original: article, title: "夜雨", content: "入夜")

        #expect(library.selection == article.id)
        #expect(library.query.isEmpty)
        #expect(library.results.first?.title == "夜雨")
        #expect(try store.personalArticles() == library.results)

        try library.delete(article)

        #expect(library.selection == nil)
        #expect(library.articles.isEmpty)
        #expect(try store.personalArticles().count == 0)
    }

    @Test("Starting an article preserves spelling and records only its source in history")
    func practice() throws {
        let workspace = PracticeWorkspace.forTesting()
        workspace.session.updateCommittedText("一")
        workspace.selectSection(.personalArticles)
        #expect(workspace.session.isPaused)
        let library = workspace.personalLibrary
        try library.load()
        try library.save(original: nil, title: "私密标题", content: "繁體，標點。\r\n\r\n下一行")
        let article = try #require(library.results.first)

        workspace.practiceArticle(article)

        #expect(workspace.section == .practice)
        #expect(workspace.session.passage.text == "繁體，標點。\n下一行")
        #expect(workspace.session.committedText.isEmpty)
        workspace.shufflePassage()
        #expect(workspace.session.passage.source == .personalArticle)
        workspace.restoreOriginalOrder()
        workspace.session.updateCommittedText(workspace.session.passage.text)

        let result = try #require(workspace.history(period: .all).entries.first)
        #expect(result.attempt.source == .personalArticle)
        #expect(result.attempt.title == nil)
        #expect(result.attempt.statistics.errorCount == 0)
    }

    @Test("Failed edits leave the original article and selection intact")
    func rejectInvalidEdit() throws {
        let library = PersonalLibrary { try PracticeStore(path: ":memory:") }
        try library.load()
        try library.save(original: nil, title: "文章", content: "正文")
        let original = try #require(library.results.first)

        #expect(throws: PersonalArticle.SaveError.invalidText) {
            try library.save(original: original, title: "", content: "修改")
        }

        #expect(library.results == [original])
        #expect(library.selection == original.id)
    }
}
