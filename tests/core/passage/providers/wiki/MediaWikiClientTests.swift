import Foundation
import Testing

@testable import TypingPractice

@MainActor
struct MediaWikiClientTests {
    @Test("A category query returns eligible pages, subcategories, and continuation parameters")
    func decodeGeneratedPages() async throws {
        let batch = try await fetchCategoryBatch("記")

        #expect(batch.pages.count == 1)
        let page = try #require(batch.pages.first)
        #expect(page.title == "山間")
        #expect(page.source == "風起了。")
        #expect(page.permalink.absoluteString == "https://zh.wikisource.org/w/index.php?oldid=123")
        #expect(batch.continuationParameters == ["continue": "gsroffset||", "gsroffset": "12"])
        #expect(batch.subcategories == ["遊記"])
    }

    @Test("An unrecognized site license excludes all pages")
    func rejectUnknownSiteLicense() async throws {
        let batch = try await fetchCategoryBatch("unknown")

        #expect(batch.pages.isEmpty)
        #expect(batch.subcategories.isEmpty)
        #expect(batch.continuationParameters == nil)
    }

    @Test("Source size limits count UTF-8 bytes, including the exact 300,000-byte boundary")
    func filterOversizedRevisions() async throws {
        let sourceAtLimit = String(repeating: "山", count: 100_000)
        let json = """
            {"query":{"rightsinfo":{"url":"https://creativecommons.org/licenses/by-sa/4.0/"},
            "pages":[
              {"ns":0,"title":"甲","revisions":[{"revid":1,"slots":{"main":{
                "contentmodel":"wikitext","content":"\(sourceAtLimit)"}}}]},
              {"ns":0,"title":"乙","revisions":[{"revid":2,"slots":{"main":{
                "contentmodel":"wikitext","content":"\(sourceAtLimit)!"}}}]}
            ]}}
            """

        let batch = try await MediaWikiResponse.decodeBatch(from: Data(json.utf8), on: .wikipedia)

        #expect(batch.pages.map(\.title) == ["甲"])
        #expect(batch.pages.first?.permalink.host == "zh.wikipedia.org")
    }

    @Test("A superseded request stops before decoding a malformed response")
    func cancelDecoding() async {
        let request = Task {
            try await MediaWikiResponse.decodeBatch(from: Data(), on: .wikisource)
        }
        request.cancel()

        await #expect(throws: CancellationError.self) {
            try await request.value
        }
    }

    @Test("The start key applies once and the end key survives pagination after wrapping")
    func encodeCategoryBounds() throws {
        let query = WikiQuery.category("記")
        let start = WikiCursor(startSortKeyPrefix: "山")
        let nextPage = WikiBatch(continuationParameters: ["gcmcontinue": "opaque"])
        let resumed = try #require(start.next(after: nextPage))
        let wrapped = try #require(resumed.next(after: WikiBatch()))
        let last = try #require(wrapped.next(after: nextPage))

        let lowerBound = URLQueryItem(name: "gcmstartsortkeyprefix", value: "山")
        let upperBound = URLQueryItem(name: "gcmendsortkeyprefix", value: "山")
        let token = URLQueryItem(name: "gcmcontinue", value: "opaque")
        #expect(query.queryItems(after: start).contains(lowerBound))
        #expect(!query.queryItems(after: resumed).contains(lowerBound))
        #expect(query.queryItems(after: resumed).contains(token))
        #expect(query.queryItems(after: wrapped).contains(upperBound))
        #expect(!query.queryItems(after: wrapped).contains(token))
        #expect(query.queryItems(after: last).contains(upperBound))
        #expect(query.queryItems(after: last).contains(token))
        #expect(last.next(after: WikiBatch()) == nil)
    }

    @Test(
        "HTTP failures, invalid JSON, and API errors reach the caller",
        arguments: ["429", "503", "invalid", "error"])
    func reportRequestFailure(_ categoryName: String) async {
        await #expect(throws: (any Error).self) { try await fetchCategoryBatch(categoryName) }
    }

    @Test("A rate limit blocks subsequent requests to that host only", arguments: [429, 503])
    func respectRetryAfter(_ status: Int) async throws {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [MockMediaWikiURLProtocol.self]
        let client = MediaWikiAPIClient(session: URLSession(configuration: configuration))
        let previous = WikiBatch(
            continuationParameters: ["gcmcontinue": "a+b", "continue": "gcmcontinue||siteinfo"])
        let cursor = try #require(WikiCursor().next(after: previous))

        await #expect(throws: URLError(.badServerResponse)) {
            try await client.fetchBatch(.category(String(status)), on: .wikisource, after: cursor)
        }

        await #expect(throws: URLError(.resourceUnavailable)) {
            try await client.fetchBatch(.category("next"), on: .wikisource, after: cursor)
        }
        let other = try await client.fetchBatch(.category("next"), on: .wikipedia, after: cursor)
        #expect(!other.pages.isEmpty)
    }

    private func fetchCategoryBatch(_ categoryName: String) async throws -> WikiBatch {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [MockMediaWikiURLProtocol.self]
        let client = MediaWikiAPIClient(session: URLSession(configuration: configuration))
        let previous = WikiBatch(
            continuationParameters: ["gcmcontinue": "a+b|甲", "continue": "gcmcontinue||siteinfo"])
        let cursor = try #require(WikiCursor().next(after: previous))
        return try await client.fetchBatch(.category(categoryName), on: .wikisource, after: cursor)
    }
}

private final class MockMediaWikiURLProtocol: URLProtocol {
    override class func canInit(with request: URLRequest) -> Bool {
        true
    }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest {
        request
    }

    override func stopLoading() {
    }

    override func startLoading() {
        guard let url = request.url, WikiSite(rawValue: url.host ?? "") != nil,
            url.path == "/w/api.php", url.absoluteString.contains("a%2Bb"),
            request.httpMethod == "GET",
            request.value(forHTTPHeaderField: "User-Agent")?.contains(
                "github.com/BOSSDAI/TypingPractice") == true,
            let queryItems = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems,
            queryItems.contains(URLQueryItem(name: "continue", value: "gcmcontinue||")),
            queryItems.contains(URLQueryItem(name: "generator", value: "categorymembers")),
            let categoryTitle = queryItems.first(where: { $0.name == "gcmtitle" })?.value
        else {
            client?.urlProtocol(self, didFailWithError: URLError(.badURL))
            return
        }
        let categoryName = String(categoryTitle.dropFirst("Category:".count))
        let statusCode = Int(categoryName) ?? 200
        let response = HTTPURLResponse(
            url: url, statusCode: statusCode, httpVersion: nil,
            headerFields: statusCode == 503 ? ["Retry-After": "30"] : nil)!
        let licenseURL =
            categoryName == "unknown"
            ? "" : "https://creativecommons.org/licenses/by-sa/4.0/deed.zh"
        var responseBody = """
            {"continue":{"gsroffset":12,"continue":"gsroffset||"},"query":{"rightsinfo":{"url":"\(licenseURL)"},
            "pages":[{"ns":0,"title":"山間","revisions":[{"revid":123,"slots":{"main":{
            "contentmodel":"wikitext","content":"風起了。"}}}]},{"ns":14,"title":"Category:遊記"},
            {"ns":0,"title":"Deleted"},{"ns":0,"title":"Data","revisions":[{"revid":1,
            "slots":{"main":{"contentmodel":"json","content":"data"}}}]}]}}
            """
        switch categoryName {
        case "invalid":
            responseBody = "invalid"
        case "error":
            responseBody = #"{"error":{"code":"ratelimited"}}"#
        default:
            break
        }
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(responseBody.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
}
