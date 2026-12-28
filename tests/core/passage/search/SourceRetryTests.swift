import Foundation
import Testing

@testable import TypingPractice

@MainActor
struct SourceRetryTests {
    @Test("Failures skip the rest of a host's categories but leave another site usable")
    func searchReachableSite() async throws {
        let client = MediaWikiClientStub()
        client.responseHandler = { query, _ in
            guard query != .category("百科") else {
                throw URLError(.timedOut)
            }
            return WikiBatch(pages: [makeProseRevision("遊記", "風起。")])
        }
        var provider = OnlinePassageProvider(
            client: client,
            roots: [
                .encyclopedia: [.category("百科")],
                .classicalProse: [.category("文")],
            ])
        let length = try #require(PassageLengthSelection(upperBound: 50))

        let result = try await provider.findPassage(
            preferredCategories: [.encyclopedia], length: length, excluding: [])

        guard case .found(let passage) = result else {
            Issue.record("A working site should still return a passage")
            return
        }
        #expect(passage.text == "风起。")
        #expect(client.requestedQueries == [.category("百科"), .category("文")])
    }

    @Test("An outage tries each site once and never reports exhaustion")
    func skipOtherCategoriesOnFailedSite() async throws {
        let client = MediaWikiClientStub()
        client.responseHandler = { _, _ in throw URLError(.timedOut) }
        var provider = OnlinePassageProvider(client: client)
        let length = try #require(PassageLengthSelection(upperBound: 500))

        await #expect(throws: URLError(.timedOut)) {
            try await provider.findPassage(preferredCategories: [], length: length, excluding: [])
        }

        #expect(client.requestedQueries.count == 2)
    }

    @Test("Cancellation is never a reason to switch sources")
    func cancelWithoutFallback() async throws {
        let client = MediaWikiClientStub()
        client.responseHandler = { _, _ in throw CancellationError() }
        var provider = OnlinePassageProvider(client: client)
        let length = try #require(PassageLengthSelection(upperBound: 500))

        await #expect(throws: CancellationError.self) {
            try await provider.findPassage(preferredCategories: [], length: length, excluding: [])
        }

        #expect(client.requestedQueries.count == 1)
    }
}
