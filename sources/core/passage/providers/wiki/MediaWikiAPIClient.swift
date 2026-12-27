import Foundation

/// MediaWiki identifiers shared by request encoding and response decoding.
nonisolated enum MediaWikiAPI {
    static let articleNamespace = 0
    static let categoryNamespace = 14
    static let mainSlot = "main"
    static let siteInfo = "siteinfo"
    static let continuationKey = "continue"
    static let batchSize = 12

    // Fetch the text and revision ID together so the source link identifies the exact text.
    static let revisionParameters = [
        "action": "query",
        "format": "json",
        "formatversion": "2",
        "prop": "revisions",
        "rvprop": "ids|content|contentmodel",
        "rvslots": mainSlot,
        "meta": siteInfo,
        "siprop": "rightsinfo",
    ]
}

nonisolated extension WikiQuery {
    /// The MediaWiki parameters that select pages for this query.
    private var selectionParameters: [String: String] {
        switch self {
        case .category(let categoryName):
            return [
                "generator": "categorymembers",
                "gcmtitle": "Category:" + categoryName,
                "gcmnamespace": "\(MediaWikiAPI.articleNamespace)|\(MediaWikiAPI.categoryNamespace)",
                "gcmtype": "page|subcat",
                "gcmlimit": String(MediaWikiAPI.batchSize),
            ]
        case .search(let searchTerms):
            return [
                "generator": "search",
                "gsrsearch": searchTerms,
                "gsrlimit": String(MediaWikiAPI.batchSize),
            ]
        case .titles(let titles):
            return ["titles": titles.joined(separator: "|")]
        }
    }

    /// Combines page selection, revision fields, and pagination into API query items.
    ///
    /// - Parameter cursor: Starting bounds or continuation parameters from an earlier batch.
    /// - Returns: Query items that preserve the generator position and request fresh license information.
    func queryItems(after cursor: WikiCursor) -> [URLQueryItem] {
        var parameters = MediaWikiAPI.revisionParameters
        parameters.merge(selectionParameters) { _, selection in
            selection
        }
        parameters.merge(cursor.continuationParameters) { original, _ in
            original
        }

        if case .search = self, cursor.samplesSearchResults {
            parameters["gsrsort"] = "random"
        }

        // MediaWiki resumes from its own token after the first page of a range.
        if case .category = self {
            if cursor.continuationParameters.isEmpty, let start = cursor.startSortKeyPrefix {
                parameters["gcmstartsortkeyprefix"] = start
            }
            parameters["gcmendsortkeyprefix"] = cursor.endSortKeyPrefix
        }

        // Request fresh license information even if MediaWiki marked siteinfo complete.
        // Leave the generator's own continuation marker untouched.
        let key = MediaWikiAPI.continuationKey
        let siteInfo = MediaWikiAPI.siteInfo
        if let token = parameters[key], token.hasSuffix("||" + siteInfo) {
            parameters[key] = String(token.dropLast(siteInfo.count))
        }
        return parameters.map {
            URLQueryItem(name: $0.key, value: $0.value)
        }
    }
}

struct MediaWikiAPIClient: MediaWikiClient {
    private let http: PassageHTTPClient

    /// Creates an uncached client or uses a supplied session for transport tests.
    ///
    /// - Parameter session: Optional session for MediaWiki requests.
    init(session: URLSession? = nil) {
        http = PassageHTTPClient(timeout: 4, session: session)
    }

    /// Fetches the latest revisions and checks the site's license for this batch.
    ///
    /// - Parameter query: The category, search expression, or page titles to look up.
    /// - Parameter site: The wiki to query and the expected host of the response.
    /// - Parameter cursor: The initial sort bounds or continuation parameters for this query.
    ///   Use `WikiCursor()` for the default starting point.
    /// - Returns: Supported wikitext revisions, subcategories, and pagination parameters.
    ///   An unrecognized site license yields an empty batch without a continuation.
    /// - Throws: A URL error for an invalid request, transport failure, unexpected host,
    ///   or non-200 status, or a decoding error for an invalid API response.
    nonisolated func fetchBatch(
        _ query: WikiQuery, on site: WikiSite, after cursor: WikiCursor
    ) async throws -> WikiBatch {
        let url = try makeURL(for: query, on: site, after: cursor)
        let data = try await http.fetch(url)
        let responseBody = try JSONDecoder().decode(MediaWikiResponse.self, from: data)
        return responseBody.makeBatch(on: site)
    }

    /// Builds a MediaWiki URL that preserves literal plus signs in query values.
    ///
    /// - Parameter query: The pages to retrieve.
    /// - Parameter site: The wiki hosting the API endpoint.
    /// - Parameter cursor: Starting bounds or continuation parameters for the query.
    /// - Returns: The API URL with page selection and continuation parameters.
    /// - Throws: `URLError.badURL` if the endpoint and query cannot form a URL.
    private nonisolated func makeURL(
        for query: WikiQuery, on site: WikiSite, after cursor: WikiCursor
    ) throws -> URL {
        var components = URLComponents()
        components.scheme = "https"
        components.host = site.rawValue
        components.path = "/w/api.php"
        components.queryItems = query.queryItems(after: cursor)
        // MediaWiki interprets a literal plus as a space, including inside opaque cursors.
        components.percentEncodedQuery = components.percentEncodedQuery?.replacingOccurrences(
            of: "+", with: "%2B")
        guard let url = components.url else {
            throw URLError(.badURL)
        }
        return url
    }
}
