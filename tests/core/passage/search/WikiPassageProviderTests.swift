import Foundation
import Testing

@testable import TypingPractice

@MainActor
struct WikiPassageProviderTests {
    // Keep pagination deterministic even when the production catalog adds starting queries.
    private let singleCategoryRoots: [PassageCategory: [WikiQuery]] = [
        .classicalProse: [.category("記")]
    ]

    // MARK: - Preview and Eligibility

    #if DEBUG
    @Test("Offline previews offer the same categories as the default online provider")
    func matchPreviewCategoriesToCatalog() throws {
        let provider = WikiPassageProvider()

        let preview = try #require(OnlinePassagePreviewData())

        #expect(preview.picker.availableCategories == provider.categories)
    }
    #endif

    @Test("The picker previews a newly discovered work with its original credits")
    func discoverUnlistedEdition() async throws {
        let client = CatalogStub()
        let title = UUID().uuidString
        let page = makeProseRevision(title, "風<!--略-->起<ref>注</ref>了。<br/>雲散。")
        client.responseHandler = { _, _ in
            WikiBatch(pages: [makeProseRevision("甲", "{{未知}}"), page])
        }
        let picker = OnlinePassagePicker(
            currentPassageText: "", userDefaults: UserDefaults(suiteName: title)!,
            provider: WikiPassageProvider(
                client: client, roots: singleCategoryRoots))
        defer { UserDefaults.standard.removePersistentDomain(forName: title) }
        picker.selectLength(50)

        await picker.loadPreview()

        let passage = try #require(picker.previewPassage)
        #expect(passage.text == "风起了。\n云散。")
        #expect(passage.metadata?.title == title)
        #expect(passage.metadata?.url == page.permalink)
        #expect(passage.metadata?.author == "張三")
        #expect(passage.metadata?.publicationDate?.year == 1082)
        #expect(passage.metadata?.license.contains("北宋作品") == true)
        #expect(
            passage.metadata?.licenseURL?.absoluteString
                == "https://creativecommons.org/licenses/by-sa/4.0/deed.zh-hans")
        #expect(passage.metadata?.attribution == String(localized: "中文维基文库贡献者"))
    }

    @Test(
        "Unsupported markup and ambiguous body tags prevent a preview",
        arguments: [
            "文<ref>注", "{{导航}}", "[[File:图.jpg]]", "<ref>注</ref>",
            "甲</onlyinclude><onlyinclude>乙", "甲</onlyinclude>{{Not-PD-US-old}}",
        ])
    func rejectAmbiguousText(_ body: String) {
        #expect(
            WikisourceEdition(makeProseRevision("甲", body))?.makePassage(in: .classicalProse) == nil
        )
    }

    // MARK: - Search Progress and Retry

    @Test("Sample the full search first, then page from the beginning without skipping titles")
    func sampleBeforePaging() async throws {
        let client = CatalogStub()
        let query = WikiQuery.search("雜文")
        let token = ["gsroffset": "12"]
        var cursors: [WikiCursor] = []
        client.responseHandler = { _, cursor in
            cursors.append(cursor)
            return WikiBatch(continuationParameters: cursor.continuationParameters.isEmpty ? token : nil)
        }
        var provider = WikiPassageProvider(client: client, roots: [.chineseProse: [query]])
        let length = try #require(PassageLengthSelection(upperBound: 500))

        let result = try await provider.findPassage(
            preferredCategories: [], length: length, excluding: [])

        guard case .exhausted = result else {
            Issue.record("Search did not finish after the last page")
            return
        }
        let next = try #require(WikiCursor().next(after: WikiBatch(continuationParameters: token)))
        #expect(cursors == [.randomSample, WikiCursor(), next])
        let sort = URLQueryItem(name: "gsrsort", value: "random")
        #expect(query.queryItems(after: .randomSample).contains(sort))
        #expect(!query.queryItems(after: WikiCursor()).contains(sort))
        #expect(!query.queryItems(after: next).contains(sort))
    }

    @Test("A complete random sample needs no second request")
    func finishSmallSearch() {
        let batch = WikiBatch()

        let next = WikiCursor.randomSample.next(after: batch)

        #expect(next == nil)
    }

    @Test("Cancelling a search before it starts prevents network requests")
    func cancelBeforeFirstRequest() async throws {
        let client = CatalogStub()
        let length = try #require(PassageLengthSelection(upperBound: 50))

        let searchTask = Task {
            var provider = WikiPassageProvider(client: client)
            return try await provider.findPassage(
                preferredCategories: [], length: length, excluding: [])
        }
        searchTask.cancel()

        await #expect(throws: CancellationError.self) { try await searchTask.value }
        #expect(client.requestedQueries.isEmpty)
    }

    @Test("A search with more pages to check keeps the previous preview")
    func keepPreviewWhenSearchCanContinue() async throws {
        let suiteName = UUID().uuidString
        let settings = try #require(UserDefaults(suiteName: suiteName))
        defer { settings.removePersistentDomain(forName: suiteName) }
        let client = CatalogStub()
        client.responseHandler = { _, cursor in
            if cursor == WikiCursor() {
                return WikiBatch(
                    pages: [makeProseRevision("遊記", "風起。")],
                    continuationParameters: ["gcmcontinue": "second"])
            }
            return WikiBatch(continuationParameters: ["gcmcontinue": "third"])
        }
        let picker = OnlinePassagePicker(
            currentPassageText: "", userDefaults: settings,
            provider: WikiPassageProvider(
                client: client, roots: singleCategoryRoots, requestLimit: 1,
                randomStart: false))
        picker.selectLength(50)

        await picker.loadPreview()

        #expect(picker.searchState == .foundMatch)
        let firstPreview = try #require(picker.previewPassage)

        picker.requestAnotherPassage()
        await picker.loadPreview()

        #expect(picker.searchState == .noMatchYet)
        #expect(picker.previewPassage == firstPreview)
    }

    @Test("Changing the length restarts the search at the first page")
    func restartSearchAfterLengthChange() async throws {
        let suiteName = UUID().uuidString
        let settings = try #require(UserDefaults(suiteName: suiteName))
        defer { settings.removePersistentDomain(forName: suiteName) }
        let client = CatalogStub()
        let proseText = String(repeating: "山", count: 59) + "。"
        client.responseHandler = { _, cursor in
            #expect(cursor == WikiCursor())
            return WikiBatch(
                pages: [makeProseRevision("遊記", proseText)],
                continuationParameters: ["gcmcontinue": "next"])
        }
        let picker = OnlinePassagePicker(
            currentPassageText: "", userDefaults: settings,
            provider: WikiPassageProvider(
                client: client, roots: singleCategoryRoots, requestLimit: 1,
                randomStart: false))

        picker.selectLength(50)

        await picker.loadPreview()

        #expect(picker.searchState == .noMatchYet)

        picker.selectLength(100)
        await picker.loadPreview()

        #expect(picker.previewPassage?.text == proseText)
        #expect(client.requestedQueries.count == 2)
    }

    @Test("A failed request retries the same page after a batch with no matching text")
    func continuePastAnEmptyBatchAndRetryTheSameCursor() async throws {
        let suite = UUID().uuidString
        defer { UserDefaults.standard.removePersistentDomain(forName: suite) }
        let client = CatalogStub()
        let next = ["continue": "gcmcontinue||", "gcmcontinue": "a+b"]
        var offline = false
        client.responseHandler = { query, cursor in
            if cursor == WikiCursor() {
                return WikiBatch(
                    pages: [makeProseRevision("甲", "舊文。")], continuationParameters: next)
            }
            #expect(cursor.continuationParameters == next)
            if offline { throw URLError(.notConnectedToInternet) }
            return WikiBatch(pages: [makeProseRevision(suite, "新文。", id: 72)])
        }
        let picker = OnlinePassagePicker(
            currentPassageText: "旧文。", userDefaults: UserDefaults(suiteName: suite)!,
            provider: WikiPassageProvider(
                client: client, roots: singleCategoryRoots, requestLimit: 1,
                randomStart: false))
        picker.selectLength(50)

        await picker.loadPreview()

        #expect(picker.searchState == .noMatchYet)

        offline = true

        picker.requestAnotherPassage()
        await picker.loadPreview()

        #expect(picker.searchState == .failed)

        offline = false

        picker.requestAnotherPassage()
        await picker.loadPreview()

        #expect(picker.previewPassage?.metadata?.title == suite)
        #expect(picker.previewPassage?.text == "新文。")
        #expect(client.requestedQueries.count == 3)
    }

    // MARK: - Category Traversal and Fallback

    @Test("Category cycles and repeated cursors eventually exhaust the search")
    func stopCategoryCyclesAndRepeatedCursors() async throws {
        let client = CatalogStub()
        client.responseHandler = { _, _ in
            WikiBatch(subcategories: ["一", "二"], continuationParameters: ["gcmcontinue": "same"])
        }
        var provider = WikiPassageProvider(
            client: client, roots: [.classicalProse: [.category("一")]], randomStart: false)
        let length = try #require(PassageLengthSelection(upperBound: 100))

        let result = try await provider.findPassage(
            preferredCategories: [], length: length, excluding: [])

        guard case .exhausted = result else {
            Issue.record("Expected exhaustion")
            return
        }
        #expect(client.requestedQueries.count == 4)
    }

    @Test("Fallback categories keep the requested length range")
    func reserveFallbackWithinOriginalRange() async throws {
        let client = CatalogStub()
        client.responseHandler = { query, _ in
            if query == .category("甲") {
                return WikiBatch(
                    pages: [makeProseRevision("短", "短。")],
                    continuationParameters: ["gcmcontinue": "next"])
            }
            return WikiBatch(pages: [
                makeProseRevision("長", String(repeating: "山", count: 2950) + "。")
            ])
        }
        var provider = WikiPassageProvider(
            client: client,
            roots: [.classicalPoetry: [.category("甲")], .classicalProse: [.category("乙")]],
            requestLimit: 2)
        let length = try #require(PassageLengthSelection(upperBound: 3000))

        let result = try await provider.findPassage(
            preferredCategories: [.classicalPoetry], length: length, excluding: [])

        guard case .found(let passage) = result else {
            Issue.record("Expected fallback")
            return
        }
        #expect(passage.characterCount == 2951)
        #expect(passage.category == .classicalProse)
        #expect(client.requestedQueries == [.category("甲"), .category("乙")])
    }

    @Test("A randomized category search wraps once and stops at its starting point")
    func wrapOnceAndPreserveEndBound() async throws {
        let client = CatalogStub()
        var pivot: String?
        var steps = 0
        client.responseHandler = { _, cursor in
            steps += 1
            switch steps {
            case 1:
                pivot = cursor.startSortKeyPrefix
                #expect(pivot != nil)
                return WikiBatch(continuationParameters: ["gcmcontinue": "high"])
            case 2:
                #expect(cursor.continuationParameters == ["gcmcontinue": "high"])
                return WikiBatch()
            case 3:
                #expect(cursor.startSortKeyPrefix == nil)
                #expect(cursor.continuationParameters.isEmpty)
                #expect(cursor.endSortKeyPrefix == pivot)
                return WikiBatch(continuationParameters: ["gcmcontinue": "low"])
            default:
                #expect(cursor.endSortKeyPrefix == pivot)
                #expect(cursor.continuationParameters["gcmcontinue"] == "low")
                return WikiBatch(pages: [makeProseRevision("新作", "新文。")])
            }
        }
        var provider = WikiPassageProvider(
            client: client, roots: singleCategoryRoots)
        let length = try #require(PassageLengthSelection(upperBound: 50))

        let result = try await provider.findPassage(
            preferredCategories: [], length: length, excluding: [])

        guard case .found(let passage) = result else {
            Issue.record("Missing result")
            return
        }
        #expect(steps == 4)
        #expect(passage.text == "新文。")
    }
}

// MARK: - Shared Test Fixtures

@MainActor
final class CatalogStub: MediaWikiClient {
    var requestedQueries: [WikiQuery] = []
    var responseHandler: (WikiQuery, WikiCursor) throws -> WikiBatch = { _, _ in WikiBatch() }

    func fetchBatch(
        _ query: WikiQuery, on site: WikiSite, after cursor: WikiCursor
    ) async throws -> WikiBatch {
        requestedQueries.append(query)
        return try responseHandler(query, cursor)
    }
}

func makeProseRevision(
    _ title: String, _ text: String, id revisionID: Int = 31, author: String = "張三"
) -> WikiRevision {
    WikiRevision(
        site: .wikisource, title: title, id: revisionID,
        source: """
            {{Header|title=\(title)|author=\(author)|year=1082|type=記}}
            <onlyinclude>\(text)</onlyinclude>{{北宋作品}}
            """)
}
