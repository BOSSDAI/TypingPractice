import Foundation
import Testing

@testable import TypingPractice

@MainActor
struct WikiPassageProviderTests {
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
            provider: WikiPassageProvider(client: client))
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

    @Test("Cancelling a search before it starts prevents network requests")
    func cancelBeforeFirstRequest() async throws {
        let client = CatalogStub()
        let length = try #require(PassageLengthSelection(upperBound: 50))

        let searchTask = Task {
            let provider = WikiPassageProvider(client: client)
            return try await provider.findPassage(
                preferredCategories: [], length: length, excluding: [])
        }
        searchTask.cancel()

        await #expect(throws: CancellationError.self) { try await searchTask.value }
        #expect(client.requestedQueries.isEmpty)
    }
}

@MainActor
final class CatalogStub: MediaWikiClient {
    var requestedQueries: [WikiQuery] = []
    var responseHandler: (WikiQuery, [String: String]) throws -> WikiBatch = { _, _ in WikiBatch() }

    func fetchBatch(
        _ query: WikiQuery, on site: WikiSite, after cursor: [String: String]
    ) async throws -> WikiBatch {
        requestedQueries.append(query)
        return try responseHandler(query, cursor)
    }
}

func makeProseRevision(_ title: String, _ text: String, id revisionID: Int = 31) -> WikiRevision {
    WikiRevision(
        site: .wikisource, title: title, id: revisionID,
        source: """
            {{Header|title=\(title)|author=張三|year=1082|type=記}}
            <onlyinclude>\(text)</onlyinclude>{{北宋作品}}
            """)
}
