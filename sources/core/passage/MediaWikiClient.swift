import Foundation

nonisolated enum WikiSite: String {
    case wikisource = "zh.wikisource.org"
    case wikipedia = "zh.wikipedia.org"
}

nonisolated enum WikiQuery: Hashable {
    case category(String)
    case search(String)
    case titles([String])
}

nonisolated struct WikiRevision: Equatable {
    let site: WikiSite
    let title: String
    let id: Int
    let source: String

    var permalink: URL {
        URL(string: "https://\(site.rawValue)/w/index.php?oldid=\(id)")!
    }
}

nonisolated struct WikiBatch {
    var pages: [WikiRevision] = []
    var subcategories: [String] = []
    var continuationParameters: [String: String]?
}

protocol MediaWikiClient {
    func fetchBatch(
        _ query: WikiQuery, on site: WikiSite, after cursor: [String: String]
    ) async throws -> WikiBatch
}

/// Ask the generator for the latest revisions so the body and attribution share one version.
struct MediaWikiAPIClient: MediaWikiClient {
    var session: URLSession = .shared

    nonisolated func fetchBatch(
        _ query: WikiQuery, on site: WikiSite, after cursor: [String: String]
    ) async throws -> WikiBatch {
        var parameters = [
            "action": "query", "format": "json", "formatversion": "2",
            "prop": "revisions", "rvprop": "ids|content|contentmodel", "rvslots": "main",
            "meta": "siteinfo", "siprop": "rightsinfo",
        ]
        switch query {
        case .category(let categoryName):
            parameters["generator"] = "categorymembers"
            parameters["gcmtitle"] = "Category:" + categoryName
            parameters["gcmtype"] = "page|subcat"
            parameters["gcmlimit"] = "12"
        case .search(let searchTerms):
            parameters["generator"] = "search"
            parameters["gsrsearch"] = searchTerms
            parameters["gsrlimit"] = "12"
        case .titles(let titles):
            parameters["titles"] = titles.joined(separator: "|")
        }
        parameters.merge(cursor) { originalValue, _ in originalValue }
        // The generator marker stays opaque. Ask for siteinfo again even when
        // the server lists it as complete, so each batch carries its own license.
        if let continuationToken = parameters["continue"], continuationToken.hasSuffix("||siteinfo")
        {
            parameters["continue"] = String(continuationToken.dropLast("siteinfo".count))
        }
        var urlComponents = URLComponents(string: "https://\(site.rawValue)/w/api.php")!
        urlComponents.queryItems = parameters.map { URLQueryItem(name: $0.key, value: $0.value) }
        urlComponents.percentEncodedQuery = urlComponents.percentEncodedQuery?.replacingOccurrences(
            of: "+", with: "%2B")
        guard let url = urlComponents.url else { throw URLError(.badURL) }
        var request = URLRequest(
            url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 8)
        let appVersion =
            Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
        request.setValue(
            "TypingPractice/\(appVersion ?? "1.0") (https://github.com/BOSSDAI/TypingPractice)",
            forHTTPHeaderField: "User-Agent")
        let (data, response) = try await session.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200, response.url?.host == site.rawValue
        else { throw URLError(.badServerResponse) }
        return try JSONDecoder().decode(Response.self, from: data).makeBatch(on: site)
    }

    private nonisolated struct Response: Decodable {
        let query: Query
        let continuationParameters: [String: ContinuationToken]?

        enum CodingKeys: String, CodingKey {
            case query
            case continuationParameters = "continue"
        }

        struct Query: Decodable {
            let rightsInfo: Rights
            let pages: [Page]?

            enum CodingKeys: String, CodingKey {
                case rightsInfo = "rightsinfo"
                case pages
            }
        }

        struct Rights: Decodable { let url: String }

        struct Page: Decodable {
            let namespaceID: Int
            let title: String
            let revisions: [Revision]?

            enum CodingKeys: String, CodingKey {
                case namespaceID = "ns"
                case title, revisions
            }
        }

        struct Revision: Decodable {
            let revisionID: Int
            let slots: [String: Slot]?

            enum CodingKeys: String, CodingKey {
                case revisionID = "revid"
                case slots
            }
        }

        struct Slot: Decodable {
            let contentModel: String?
            let content: String?

            enum CodingKeys: String, CodingKey {
                case contentModel = "contentmodel"
                case content
            }
        }

        // Search offsets are numbers. Category markers are opaque strings.
        struct ContinuationToken: Decodable {
            let value: String
            init(from decoder: Decoder) throws {
                let container = try decoder.singleValueContainer()
                if let numericToken = try? container.decode(Int.self) {
                    value = String(numericToken)
                } else {
                    value = try container.decode(String.self)
                }
            }
        }

        func makeBatch(on site: WikiSite) -> WikiBatch {
            let licenseBaseURL = "https://creativecommons.org/licenses/by-sa/4.0/"
            let acceptedLicenseURLs = [
                licenseBaseURL, licenseBaseURL + "deed.zh", licenseBaseURL + "deed.zh-hans",
            ]
            guard acceptedLicenseURLs.contains(query.rightsInfo.url)
            else { return WikiBatch() }

            var batch = WikiBatch(
                continuationParameters: continuationParameters?.mapValues(\.value))
            for page in query.pages ?? [] {
                if page.namespaceID == 14,
                    let subcategoryName = page.title.split(separator: ":", maxSplits: 1).last
                {
                    batch.subcategories.append(String(subcategoryName))
                }
                guard page.namespaceID == 0, !page.title.contains("消歧義"),
                    !page.title.contains("消歧义"),
                    let revision = page.revisions?.first, revision.revisionID > 0,
                    let mainSlot = revision.slots?["main"], mainSlot.contentModel == "wikitext",
                    let source = mainSlot.content, source.utf8.count <= 300_000
                else { continue }
                batch.pages.append(
                    WikiRevision(
                        site: site, title: page.title, id: revision.revisionID, source: source))
            }
            return batch
        }
    }
}
