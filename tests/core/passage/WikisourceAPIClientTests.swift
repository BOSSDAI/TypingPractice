import Foundation
import Testing

@testable import TypingPractice

@MainActor
struct WikisourceAPIClientTests {
    @Test("The REST client retrieves the requested revision and builds its permanent link")
    func fetchPageRevision() async throws {
        let client = makeClient()
        let pageRevision = try await client.fetchPageRevision(id: 123)

        #expect(pageRevision.id == 123)
        #expect(pageRevision.title == "山間")
        #expect(pageRevision.contentModel == "wikitext")
        #expect(pageRevision.source == "風起了。")
        #expect(
            pageRevision.permalink.absoluteString == "https://zh.wikisource.org/w/index.php?oldid=123")
    }

    /// - Parameter status: The HTTP status the test protocol returns for this revision ID.
    @Test("HTTP failures are reported before decoding", arguments: [404, 503])
    func rejectHTTPFailure(_ status: Int) async {
        let client = makeClient()
        await #expect(throws: URLError(.badServerResponse)) {
            try await client.fetchPageRevision(id: status)
        }
    }

    /// - Parameter revisionID: Selects either malformed JSON or a response missing revision fields.
    @Test("Invalid JSON and incomplete revisions fail decoding", arguments: [1, 2])
    func rejectMalformedResponse(_ revisionID: Int) async {
        let client = makeClient()
        await #expect(throws: DecodingError.self) {
            try await client.fetchPageRevision(id: revisionID)
        }
    }

    /// - Returns: An API client whose requests are handled entirely by the test protocol.
    private func makeClient() -> WikisourceAPIClient {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [WikisourceURLProtocol.self]
        return WikisourceAPIClient(session: URLSession(configuration: configuration))
    }
}

/// Select a response by revision ID so concurrent requests never share mutable test state.
private final class WikisourceURLProtocol: URLProtocol {
    /// Intercepts all requests in the test session to prevent network access.
    ///
    /// - Parameter request: The outgoing request offered by the session.
    /// - Returns: Always `true`, including for requests with unexpected URLs.
    override class func canInit(with request: URLRequest) -> Bool {
        true
    }

    /// Preserves the URL and headers for request validation.
    ///
    /// - Parameter request: The original request built by the API client.
    /// - Returns: The request unchanged.
    override class func canonicalRequest(for request: URLRequest) -> URLRequest {
        request
    }

    /// Validates the request URL and client identity before returning the test response.
    override func startLoading() {
        guard let url = request.url, let revisionID = Int(url.lastPathComponent),
            let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String,
            request.httpMethod == "GET",
            url.absoluteString == "https://zh.wikisource.org/w/rest.php/v1/revision/\(revisionID)",
            request.value(forHTTPHeaderField: "User-Agent")
                == "TypingPractice/\(version) (https://github.com/BOSSDAI/TypingPractice)"
        else {
            client?.urlProtocol(self, didFailWithError: URLError(.badURL))
            return
        }

        let status = [404, 503].contains(revisionID) ? revisionID : 200
        guard let response = HTTPURLResponse(
            url: url, statusCode: status, httpVersion: nil, headerFields: nil)
        else {
            client?.urlProtocol(self, didFailWithError: URLError(.badServerResponse))
            return
        }

        let body: String
        switch revisionID {
        case 123:
            body = """
                {"id":123,"page":{"title":"山間"},"content_model":"wikitext","source":"風起了。"}
                """
        case 1:
            body = "Invalid JSON"
        default:
            body = #"{"errorKey":"rest-nonexistent-revision"}"#
        }

        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(body.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }

    /// The response is delivered synchronously, leaving no pending work to cancel.
    override func stopLoading() {}
}
