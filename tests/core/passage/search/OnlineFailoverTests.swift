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
        let wiki = MediaWikiClientStub()
        wiki.responseHandler = { _, _ in throw URLError(.timedOut) }
        let provider = WikiPassageProvider(
            client: wiki,
            roots: [.classicalPoetry: [.category("诗")], .encyclopedia: [.category("地理")]],
            alternative: IndependentPassageSearch(download: download))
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
        let wiki = MediaWikiClientStub()
        wiki.responseHandler = { _, _ in throw URLError(.timedOut) }
        let download = chinesePoetryFixture(
            contents: """
                {"chapter":"甲","paragraphs":["風。"]}
                """)
        var provider = WikiPassageProvider(
            client: wiki, roots: [.classicalProse: [.category("文")]],
            alternative: IndependentPassageSearch(download: download))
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
        let wiki = MediaWikiClientStub()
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
            alternative: IndependentPassageSearch(download: download))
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
        let wiki = MediaWikiClientStub()
        wiki.responseHandler = { _, _ in throw URLError(.notConnectedToInternet) }
        let provider = WikiPassageProvider(
            client: wiki,
            alternative: IndependentPassageSearch(download: { _ in throw URLError(.timedOut) }))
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

    // TEST_RUNNER_VERIFY_BACKUP_CATEGORY=chineseFiction runs just one GitHub catalog
    // to avoid exhausting the unauthenticated API quota during review.
    private nonisolated static var liveCases: [(PassageCategory, Int)] {
        let cases: [(PassageCategory, Int)] = [
            (.classicalPoetry, 50), (.classicalProse, 500), (.classicalProse, 3_000),
            (.chineseFiction, 3_000), (.chineseProse, 500), (.quotation, 50),
            (.dailyConversation, 100), (.foreignFiction, 500), (.foreignProse, 500),
            (.encyclopedia, 150),
        ]
        let environment = ProcessInfo.processInfo.environment
        if let name = environment["VERIFY_BACKUP_CATEGORY"] {
            return cases.filter { $0.0.rawValue == name }
        }
        return cases.filter { WikiPassageCatalog.classicalCategories.contains($0.0) }
    }

    @Test(
        "Discover and redraw from the live independent catalog during a wiki outage",
        .enabled(
            if: ProcessInfo.processInfo.environment["VERIFY_ONLINE_PASSAGES"] == "1"
                || ProcessInfo.processInfo.environment["VERIFY_BACKUP_CATEGORY"] != nil),
        .serialized, arguments: liveCases)
    func discoverDuringOutage(category: PassageCategory, upperBound: Int) async throws {
        let suite = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let wiki = MediaWikiClientStub()
        wiki.responseHandler = { _, _ in throw URLError(.timedOut) }
        let provider = WikiPassageProvider(
            client: wiki, roots: [category: [.category("目录")]],
            alternative: IndependentPassageSearch())
        let picker = OnlinePassagePicker(
            currentPassageText: "", userDefaults: defaults, provider: provider)
        let length = try #require(PassageLengthSelection(upperBound: upperBound))
        picker.selectLength(upperBound)

        await loadLivePreview(picker)

        let first = try #require(picker.previewPassage)
        #expect(first.category == category)
        #expect(length.range.contains(first.characterCount))
        #expect(!wiki.requestedQueries.isEmpty)

        picker.requestAnotherPassage()
        await loadLivePreview(picker)

        let second = try #require(picker.confirmPreview())
        #expect(second.text != first.text)
        #expect(second.category == category)
        #expect(length.range.contains(second.characterCount))
        #expect(second.metadata?.url.host == "github.com")
        #expect(second.metadata?.licenseURL != nil)
        #expect(PracticeSession(passage: second).passage == second)
    }

    private func loadLivePreview(_ picker: OnlinePassagePicker) async {
        await picker.loadPreview()
        if picker.searchState == .noMatchYet {
            picker.requestAnotherPassage()
            await picker.loadPreview()
        }
    }
}
