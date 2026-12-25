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
    }

    @Test(
        "HTTP failures, invalid JSON, and API errors reach the caller",
        arguments: ["429", "503", "invalid", "error"])
    func reportRequestFailure(_ categoryName: String) async {
        await #expect(throws: (any Error).self) { try await fetchCategoryBatch(categoryName) }
    }

    private func fetchCategoryBatch(_ categoryName: String) async throws -> WikiBatch {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [MockMediaWikiURLProtocol.self]
        let client = MediaWikiAPIClient(session: URLSession(configuration: configuration))
        return try await client.fetchBatch(
            .category(categoryName), on: .wikisource,
            after: ["gcmcontinue": "a+b|甲", "continue": "gcmcontinue||siteinfo"])
    }
}

private final class MockMediaWikiURLProtocol: URLProtocol {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}

    override func startLoading() {
        guard let url = request.url, url.host == "zh.wikisource.org", url.path == "/w/api.php",
            url.absoluteString.contains("a%2Bb"), request.httpMethod == "GET",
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
            url: url, statusCode: statusCode, httpVersion: nil, headerFields: nil)!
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
        if categoryName == "invalid" { responseBody = "invalid" }
        if categoryName == "error" { responseBody = #"{"error":{"code":"ratelimited"}}"# }
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(responseBody.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
}
