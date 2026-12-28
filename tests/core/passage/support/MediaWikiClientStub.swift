@testable import TypingPractice

@MainActor
final class MediaWikiClientStub: MediaWikiClient {
    var requestedQueries: [WikiQuery] = []
    var responseHandler: (WikiQuery, WikiCursor) throws -> WikiBatch = { _, _ in WikiBatch() }

    func fetchBatch(
        _ query: WikiQuery, on site: WikiSite, after cursor: WikiCursor
    ) async throws -> WikiBatch {
        requestedQueries.append(query)
        return try responseHandler(query, cursor)
    }
}
