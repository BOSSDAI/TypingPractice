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
        #expect(wiki.requestedQueries.count == 2)
        #expect(second.category == first.category)
        #expect(second.metadata?.url.host == "github.com")
        #expect(PracticeSession(passage: second).passage == second)
    }

    @Test("A redraw tries the wikis again when the independent volume has no new text")
    func recoverPrimarySource() async throws {
        let wiki = CatalogStub()
        wiki.responseHandler = { _, _ in throw URLError(.timedOut) }
        let download = chinesePoetryFixture(
            contents: """
                {"chapter":"甲","paragraphs":["風。"]}
                """)
        var provider = WikiPassageProvider(
            client: wiki, roots: [.classicalProse: [.category("文")]],
            alternative: ChinesePoetrySearch(download: download))
        let length = try #require(PassageLengthSelection(upperBound: 50))
        let first = try await provider.findPassage(
            preferredCategories: [], length: length, excluding: [])
        guard case .found(let passage) = first else {
            Issue.record("No independent match")
            return
        }

        wiki.responseHandler = { _, _ in WikiBatch(pages: [makeProseRevision("遊記", "雲。")]) }
        let second = try await provider.findPassage(
            preferredCategories: [], length: length, excluding: [passage.text])

        guard case .found(let recovered) = second else {
            Issue.record("Missing match from the recovered source")
            return
        }
        #expect(recovered.text == "云。")
        #expect(wiki.requestedQueries.count == 2)
    }

    @Test("An empty but paginated wiki leaves room to switch the other source")
    func switchBeforePagingReachableWiki() async throws {
        let wiki = CatalogStub()
        var page = 0
        wiki.responseHandler = { query, _ in
            if query == .category("文") {
                throw URLError(.timedOut)
            }
            page += 1
            return WikiBatch(continuationParameters: ["next": String(page)])
        }
        let download = chinesePoetryFixture(
            contents: """
                {"chapter":"甲","paragraphs":["風。"]}
                """)
        var provider = WikiPassageProvider(
            client: wiki,
            roots: [
                .classicalProse: [.category("文")], .encyclopedia: [.category("百科")],
                .chineseFiction: [.category("小说")],
            ],
            alternative: ChinesePoetrySearch(download: download))
        let length = try #require(PassageLengthSelection(upperBound: 50))

        let result = try await provider.findPassage(
            preferredCategories: [.classicalProse, .encyclopedia], length: length, excluding: [])

        guard case .found(let match) = result else {
            Issue.record("The reachable wiki consumed the independent catalog's budget")
            return
        }
        #expect(match.text == "风。")
        #expect(wiki.requestedQueries.count == 2)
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
        // Exercise the default all-category search at 500 and isolate each endpoint at the extremes.
        let useDefaults = upperBound == PassageLengthSelection.defaultUpperBound
        let roots =
            useDefaults ? WikiPassageCatalog.queriesByCategory : [category: [.category("目录")]]
        let provider = WikiPassageProvider(
            client: wiki, roots: roots, alternative: ChinesePoetrySearch())
        let picker = OnlinePassagePicker(
            currentPassageText: "", userDefaults: defaults, provider: provider)
        let length = try #require(PassageLengthSelection(upperBound: upperBound))
        picker.selectLength(upperBound)

        await picker.loadPreview()

        let first = try #require(picker.previewPassage)
        #expect(first.category == category)
        #expect(length.range.contains(first.characterCount))
        #expect(wiki.requestedQueries.count == (useDefaults ? 2 : 1))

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
