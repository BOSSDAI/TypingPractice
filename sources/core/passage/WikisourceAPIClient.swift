import Foundation

/// Fetches Chinese Wikisource revisions through the MediaWiki REST API.
struct WikisourceAPIClient: WikisourceClient {
    private let session: URLSession

    /// Creates a client for the Chinese Wikisource REST API.
    ///
    /// - Parameter session: The URL session for revision requests. Defaults to the shared session.
    init(session: URLSession = .shared) {
        self.session = session
    }

    /// Fetches a specific page revision through the MediaWiki REST API.
    ///
    /// - Parameter id: The MediaWiki revision ID identifying the exact version to retrieve.
    /// - Returns: The page title, content model, raw source, and permanent link for that revision.
    /// - Throws: A URL error for a failed request or non-200 response, or a decoding
    ///   error if the response lacks the required revision fields.
    func fetchPageRevision(id: Int) async throws -> WikisourcePageRevision {
        guard let siteURL = URL(string: "https://zh.wikisource.org/w/") else {
            throw URLError(.badURL)
        }
        let pageRevisionURL = siteURL.appending(path: "rest.php/v1/revision/\(id)")
        var request = URLRequest(url: pageRevisionURL, timeoutInterval: Self.requestTimeout)
        request.setValue(Self.userAgent, forHTTPHeaderField: "User-Agent")

        let (data, response) = try await session.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else {
            throw URLError(.badServerResponse)
        }

        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        let pageRevision = try decoder.decode(PageRevisionResponse.self, from: data)
        let permalink = siteURL.appending(path: "index.php").appending(queryItems: [
            URLQueryItem(name: "oldid", value: String(pageRevision.id))
        ])
        return WikisourcePageRevision(
            id: pageRevision.id, title: pageRevision.page.title,
            contentModel: pageRevision.contentModel, source: pageRevision.source, permalink: permalink)
    }

    // MARK: - Request Settings

    private static let requestTimeout: TimeInterval = 15

    /// Wikimedia asks API clients to identify the application and provide a contact URL.
    private static let userAgent: String = {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
        let client = version.map { "TypingPractice/\($0)" } ?? "TypingPractice"
        return "\(client) (https://github.com/BOSSDAI/TypingPractice)"
    }()

    // MARK: - MediaWiki Response

    private struct PageRevisionResponse: Decodable {
        let id: Int
        let page: Page
        let contentModel: String
        let source: String

        struct Page: Decodable {
            let title: String
        }
    }
}
