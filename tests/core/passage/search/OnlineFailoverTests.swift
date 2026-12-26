import Foundation
import Testing

@testable import TypingPractice

@MainActor
struct OnlineFailoverTests {
    @Test("With both wikis down a fresh picker can preview, redraw and load a poem")
    func coldStart() async throws {
        let download = chinesePoetryFixture(
            contents: """
                [{"volume":"卷一","title":"甲","author":"甲","paragraphs":["風。"]},
                 {"volume":"卷一","title":"乙","author":"乙","paragraphs":["雲。"]}]
                """)
        let suite = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let wiki = CatalogStub()
        wiki.responseHandler = { _, _ in throw URLError(.timedOut) }
        let provider = WikiPassageProvider(
            client: wiki,
            roots: [.classicalPoetry: [.category("诗")], .encyclopedia: [.category("地理")]],
            alternative: ChinesePoetrySearch(download: download))
        let picker = OnlinePassagePicker(
            currentPassageText: "", userDefaults: defaults, provider: provider)
        picker.selectLength(50)

        await picker.loadPreview()

        let first = try #require(picker.previewPassage)
        #expect(first.category == .classicalPoetry)
        #expect(wiki.requestedQueries.count == 2)

        picker.requestAnotherPassage()
        await picker.loadPreview()

        let second = try #require(picker.confirmPreview())
        #expect(Set([first.text, second.text]) == ["风。", "云。"])
        #expect(second.category == first.category)
        #expect(second.metadata?.url.host == "github.com")
        #expect(PracticeSession(passage: second).passage == second)
    }

    @Test("Retry after a complete outage keeps the selected category and character range")
    func retryAllSources() async throws {
        let suite = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let wiki = CatalogStub()
        wiki.responseHandler = { _, _ in throw URLError(.notConnectedToInternet) }
        let provider = WikiPassageProvider(
            client: wiki,
            alternative: ChinesePoetrySearch(download: { _ in throw URLError(.timedOut) }))
        let picker = OnlinePassagePicker(
            currentPassageText: "", userDefaults: defaults, provider: provider)
        picker.selectCategories([.classicalProse])
        picker.selectLength(50)

        await picker.loadPreview()

        #expect(picker.searchState == .failed)
        #expect(picker.previewPassage == nil)

        wiki.responseHandler = { _, _ in WikiBatch(pages: [makeProseRevision("遊記", "風起。")]) }
        picker.requestAnotherPassage()
        await picker.loadPreview()

        #expect(picker.previewPassage?.text == "风起。")
        #expect(picker.previewPassage?.category == .classicalProse)
    }

    @Test(
        "Discover and redraw from the live independent catalog during a wiki outage",
        .enabled(if: ProcessInfo.processInfo.environment["VERIFY_ONLINE_PASSAGES"] == "1"),
        .serialized,
        arguments: [
            (PassageCategory.classicalPoetry, 50), (.classicalProse, 500),
            (.classicalProse, 3_000),
        ])
    func discoverDuringOutage(category: PassageCategory, upperBound: Int) async throws {
        let suite = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let wiki = CatalogStub()
        wiki.responseHandler = { _, _ in throw URLError(.timedOut) }
        let provider = WikiPassageProvider(
            client: wiki, roots: [category: [.category("目录")]], alternative: ChinesePoetrySearch())
        let picker = OnlinePassagePicker(
            currentPassageText: "", userDefaults: defaults, provider: provider)
        let length = try #require(PassageLengthSelection(upperBound: upperBound))
        picker.selectLength(upperBound)

        await picker.loadPreview()

        let first = try #require(picker.previewPassage)
        #expect(first.category == category)
        #expect(length.range.contains(first.characterCount))

        picker.requestAnotherPassage()
        await picker.loadPreview()

        let second = try #require(picker.confirmPreview())
        #expect(second.text != first.text)
        #expect(second.category == category)
        #expect(length.range.contains(second.characterCount))
        #expect(second.metadata?.licenseURL?.host == "github.com")
        #expect(PracticeSession(passage: second).passage == second)
    }
}
