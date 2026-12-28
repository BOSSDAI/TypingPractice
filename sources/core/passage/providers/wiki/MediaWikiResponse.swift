import Foundation

/// The JSON envelope for an Action API query. Only the converted batch leaves the client.
nonisolated struct MediaWikiResponse: Decodable {
    private let query: QueryResult
    private let continuationParameters: [String: ContinuationToken]?

    private enum CodingKeys: String, CodingKey {
        case query
        case continuationParameters = "continue"
    }

    private struct QueryResult: Decodable {
        let rightsInfo: Rights
        let pages: [Page]?

        private enum CodingKeys: String, CodingKey {
            case rightsInfo = "rightsinfo"
            case pages
        }
    }

    private struct Rights: Decodable {
        let url: String
    }

    private struct Page: Decodable {
        let namespaceID: Int
        let title: String
        let revisions: [Revision]?

        private enum CodingKeys: String, CodingKey {
            case namespaceID = "ns"
            case title, revisions
        }

        private static let maximumSourceBytes = 300_000

        var subcategoryName: String? {
            guard namespaceID == MediaWikiAPI.categoryNamespace else {
                return nil
            }
            return title.split(separator: ":", maxSplits: 1).last.map(String.init)
        }

        /// Extracts the latest readable article revision, skipping unsuitable practice pages.
        ///
        /// - Parameter site: The wiki that supplied this page.
        /// - Returns: The main wikitext revision, or `nil` for a non-article, disambiguation
        ///   page, missing revision, unsupported format, or oversized source.
        func makeRevision(on site: WikiSite) -> WikiRevision? {
            guard namespaceID == MediaWikiAPI.articleNamespace,
                !title.contains("消歧義"), !title.contains("消歧义"),
                let revision = revisions?.first, revision.revisionID > 0,
                let slot = revision.slots?[MediaWikiAPI.mainSlot], slot.contentModel == "wikitext",
                let source = slot.content, source.utf8.count <= Self.maximumSourceBytes
            else {
                return nil
            }
            return WikiRevision(site: site, title: title, id: revision.revisionID, source: source)
        }
    }

    private struct Revision: Decodable {
        let revisionID: Int
        let slots: [String: Slot]?

        private enum CodingKeys: String, CodingKey {
            case revisionID = "revid"
            case slots
        }
    }

    private struct Slot: Decodable {
        let contentModel: String?
        let content: String?

        private enum CodingKeys: String, CodingKey {
            case contentModel = "contentmodel"
            case content
        }
    }

    // Search offsets are numbers. Category markers are opaque strings.
    private struct ContinuationToken: Decodable {
        let value: String

        /// Decodes a numeric search offset or an opaque string marker as a query value.
        ///
        /// - Parameter decoder: The decoder positioned at one continuation value.
        /// - Throws: A decoding error if the value is neither an integer nor a string.
        init(from decoder: Decoder) throws {
            let container = try decoder.singleValueContainer()
            if let numericToken = try? container.decode(Int.self) {
                value = String(numericToken)
            } else {
                value = try container.decode(String.self)
            }
        }
    }

    /// Decodes revisions and filters unsupported pages away from the UI actor.
    ///
    /// - Parameters:
    ///   - data: JSON returned by the Action API.
    ///   - site: The source used to link each revision.
    /// - Returns: A batch of eligible pages and continuation tokens.
    /// - Throws: A cancellation or JSON decoding error.
    @concurrent
    static func decodeBatch(from data: Data, on site: WikiSite) async throws -> WikiBatch {
        try Task.checkCancellation()
        let response = try JSONDecoder().decode(Self.self, from: data)
        try Task.checkCancellation()
        return response.makeBatch(on: site)
    }

    /// Converts the response into a batch without exposing the nested API types.
    ///
    /// - Parameter site: The wiki that supplied the revisions and hosts their permanent links.
    /// - Returns: Eligible revisions, subcategory names, and pagination parameters.
    ///   An unrecognized license yields an empty batch without a continuation.
    private func makeBatch(on site: WikiSite) -> WikiBatch {
        guard WikiSite.acceptedLicenseURLs.contains(query.rightsInfo.url) else {
            return WikiBatch()
        }
        let pages = query.pages ?? []
        return WikiBatch(
            pages: pages.compactMap {
                $0.makeRevision(on: site)
            },
            subcategories: pages.compactMap(\.subcategoryName),
            continuationParameters: continuationParameters?.mapValues(\.value))
    }
}
