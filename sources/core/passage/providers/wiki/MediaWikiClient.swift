import Foundation

nonisolated enum WikiSite: String {
    case wikisource = "zh.wikisource.org"
    case wikipedia = "zh.wikipedia.org"

    // Both sites must declare CC BY-SA 4.0. Display the Simplified Chinese deed.
    private static let licenseBaseURL = "https://creativecommons.org/licenses/by-sa/4.0/"
    private static let chineseDeed = licenseBaseURL + "deed.zh-hans"
    static let ccBySA4LicenseURL = URL(string: chineseDeed)
    static let acceptedLicenseURLs: Set<String> = [
        licenseBaseURL, licenseBaseURL + "deed.zh", chineseDeed,
    ]
}

nonisolated enum WikiQuery: Hashable {
    case category(String)
    case search(String)
    case titles([String])
}

/// One revision with the source and attribution needed to build a passage.
nonisolated struct WikiRevision: Equatable {
    let site: WikiSite
    let title: String
    let id: Int
    let source: String

    /// A permanent link to this revision, even after the page changes.
    var permalink: URL {
        URL(string: "https://\(site.rawValue)/w/index.php?oldid=\(id)")!
    }
}

/// The result of one request, independent of the API's JSON structure.
nonisolated struct WikiBatch {
    var pages: [WikiRevision] = []
    var subcategories: [String] = []
    var continuationParameters: [String: String]?
}

/// A category can start partway through its sort order and wrap around once.
/// Search offsets and other continuation values come directly from MediaWiki.
nonisolated struct WikiCursor: Hashable {
    /// Start with a sample across all search results, independent of relevance.
    static let randomSample = WikiCursor(samplesSearchResults: true)

    let samplesSearchResults: Bool
    private(set) var continuationParameters: [String: String] = [:]
    private(set) var startSortKeyPrefix: String?
    private(set) var endSortKeyPrefix: String?

    /// Creates a position for the first page of a query.
    ///
    /// - Parameter startSortKeyPrefix: A category sort key to start at, or `nil` to start
    ///   at the beginning. Only a search with a starting key wraps around.
    init(startSortKeyPrefix: String? = nil) {
        self.startSortKeyPrefix = startSortKeyPrefix
        samplesSearchResults = false
    }

    private init(samplesSearchResults: Bool) {
        self.samplesSearchResults = samplesSearchResults
    }

    /// Advances within the current range, then checks the portion before a random start.
    ///
    /// - Parameter batch: The response for this position.
    /// - Returns: The next position, or `nil` when the entire range has been searched.
    func next(after batch: WikiBatch) -> WikiCursor? {
        if let continuation = batch.continuationParameters {
            // A new random ordering makes the sample's offset unusable. Page from
            // the beginning in stable order and let the directory skip seen titles.
            if samplesSearchResults {
                return WikiCursor()
            }
            var next = self
            next.continuationParameters = continuation
            return next
        }
        guard let startSortKeyPrefix else {
            return nil
        }
        var wrapped = WikiCursor()
        wrapped.endSortKeyPrefix = startSortKeyPrefix
        return wrapped
    }
}

protocol MediaWikiClient: Sendable {
    /// Fetches one batch of revisions from a MediaWiki site.
    ///
    /// - Parameter query: A category, search expression, or list of page titles.
    /// - Parameter site: The site that owns the requested pages.
    /// - Parameter cursor: Starting or continuation parameters for this query.
    ///   Use `WikiCursor()` to start at the default position.
    /// - Returns: Eligible revisions, subcategory names, and any parameters for the next batch.
    /// - Throws: An error if the request fails or the response cannot be decoded.
    func fetchBatch(
        _ query: WikiQuery, on site: WikiSite, after cursor: WikiCursor
    ) async throws -> WikiBatch
}
