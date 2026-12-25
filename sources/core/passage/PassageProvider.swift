import Foundation

enum PassageSearchResult {
    case found(Passage)
    case noMatchYet
    case exhausted
}

protocol PassageProvider {
    var categories: Set<PassageCategory> { get }

    /// Restarts the search so earlier pages can be checked against the new filters.
    mutating func resetSearch()

    /// Searches for a passage that fits the selected length and has not already been shown.
    ///
    /// - Parameter preferredCategories: Categories to try first. An empty set allows all categories.
    /// - Parameter length: The character count range to use even when trying other categories.
    /// - Parameter excludedTexts: The current exercise and any previews already shown.
    /// - Returns: A match, `noMatchYet` if more pages remain, or `exhausted` if none remain.
    /// - Throws: A cancellation error or an error fetching or decoding a page.
    mutating func findPassage(
        preferredCategories: Set<PassageCategory>, length: PassageLengthSelection,
        excluding excludedTexts: Set<String>
    ) async throws -> PassageSearchResult
}

/// A value snapshot belongs to one set of filters in one picker. Keep only directory
/// positions and titles between draws. Revalidate the revision even on a revisit.
struct WikiPassageProvider: PassageProvider {
    let client: any MediaWikiClient
    let roots: [PassageCategory: [WikiQuery]]
    let requestLimit: Int
    var categories: Set<PassageCategory> { Set(roots.keys) }

    private var directories: [PassageCategory: Directory] = [:]
    private var searchStartTime: ContinuousClock.Instant?

    /// Creates a provider with an independent search position for each category.
    ///
    /// - Parameter client: Fetches page revisions and continuation parameters from MediaWiki.
    /// - Parameter roots: The starting queries for each supported category.
    /// - Parameter requestLimit: The maximum number of requests per call to `findPassage`.
    init(
        client: any MediaWikiClient = MediaWikiAPIClient(),
        roots: [PassageCategory: [WikiQuery]] = WikiPassageCatalog.queriesByCategory,
        requestLimit: Int = 8
    ) {
        self.client = client
        self.roots = roots
        self.requestLimit = requestLimit
    }

    /// Clears saved cursors, visited titles, and the search timer while keeping the catalog.
    mutating func resetSearch() {
        directories.removeAll()
        searchStartTime = nil
    }

    /// Resumes the search, reserving some requests for fallback categories.
    ///
    /// Call again after `noMatchYet` to continue. A failed request leaves its page
    /// available for retry. Search progress expires ten minutes after the search starts.
    ///
    /// - Parameter preferredCategories: Categories to search first. An empty set includes all
    ///   supported categories in the first pass.
    /// - Parameter length: The required character count range, including for fallback categories.
    /// - Parameter excludedTexts: Texts to skip, including the current exercise and prior previews.
    /// - Returns: `found` with a matching passage, `noMatchYet` if the request or time limit
    ///   was reached with pages left to check, or `exhausted` if no pages remain.
    /// - Throws: `CancellationError` if the task is cancelled, or a MediaWiki client error
    ///   if a request fails or its response cannot be decoded.
    mutating func findPassage(
        preferredCategories: Set<PassageCategory>, length: PassageLengthSelection,
        excluding excludedTexts: Set<String>
    ) async throws -> PassageSearchResult {
        try Task.checkCancellation()
        let now = ContinuousClock.now
        if searchStartTime == nil || now - (searchStartTime ?? now) > .seconds(600) {
            searchStartTime = now
            directories = roots.mapValues { Directory(roots: $0) }
        }

        let selected =
            preferredCategories.isEmpty ? categories : preferredCategories.intersection(categories)
        let fallback = categories.subtracting(selected)
        let reserve = fallback.isEmpty ? 0 : min(3, requestLimit / 2)
        var remaining = requestLimit
        let deadline = now + .seconds(12)
        for (group, floor) in [(selected, reserve), (fallback, 0), (selected, 0)] {
            while remaining > floor && ContinuousClock.now < deadline {
                var order = group.shuffled()
                if group == categories && Bool.random() {
                    let classicalCategories = WikiPassageCatalog.classicalCategories
                    order =
                        order.filter { !classicalCategories.contains($0) }
                        + order.filter { classicalCategories.contains($0) }
                }
                let before = remaining
                for category in order where remaining > floor && ContinuousClock.now < deadline {
                    guard var directory = directories[category],
                        let request = directory.dequeueRequest()
                    else { continue }
                    try Task.checkCancellation()
                    remaining -= 1
                    let batch = try await client.fetchBatch(
                        request.query, on: .wikisource, after: request.continuationParameters)
                    try Task.checkCancellation()
                    let matches = directory.findMatches(
                        request, batch: batch, category: category, length: length,
                        excluding: excludedTexts)
                    directories[category] = directory
                    if let match = matches.values.randomElement() { return .found(match) }
                }
                if before == remaining { break }
            }
        }
        return directories.values.contains(where: \.hasMore) ? .noMatchYet : .exhausted
    }
}

private struct CatalogRequest: Hashable {
    let query: WikiQuery
    var continuationParameters: [String: String] = [:]
    var parentTitle: String?
    var remainingChapterTitles: [String] = []

    static func makeChapterRequest(for parentTitle: String, chapterTitles: [String])
        -> CatalogRequest
    {
        let chapterBatchSize = 3
        return CatalogRequest(
            query: .titles([parentTitle] + chapterTitles.prefix(chapterBatchSize)),
            parentTitle: parentTitle,
            remainingChapterTitles: Array(chapterTitles.dropFirst(chapterBatchSize)))
    }
}

private struct Directory {
    private var queue: [CatalogRequest] = []
    private var visited: Set<CatalogRequest> = []
    private var seenTitles: Set<String> = []
    private var revisits: [CatalogRequest] = []

    var hasMore: Bool { !queue.isEmpty || !revisits.isEmpty }

    init(roots: [WikiQuery]) {
        for root in roots.shuffled() { enqueue(CatalogRequest(query: root)) }
    }

    private mutating func enqueue(_ request: CatalogRequest) {
        if visited.insert(request).inserted { queue.append(request) }
    }

    mutating func dequeueRequest() -> CatalogRequest? {
        if !queue.isEmpty { return queue.removeFirst() }
        return revisits.isEmpty ? nil : revisits.removeFirst()
    }

    mutating func advance(_ request: CatalogRequest, with batch: WikiBatch) -> [WikiRevision] {
        if case .titles(let titles) = request.query {
            return batch.pages.filter { titles.contains($0.title) }
        }
        for name in batch.subcategories.shuffled() {
            enqueue(CatalogRequest(query: .category(name)))
        }
        if let nextPageParameters = batch.continuationParameters {
            enqueue(
                CatalogRequest(query: request.query, continuationParameters: nextPageParameters))
        }
        return batch.pages.filter { seenTitles.insert($0.title).inserted }
    }

    /// A chapter draw re-reads the parent page and its linked chapters in one request.
    /// Each work has at most one slot, even if several chapters or excerpts fit.
    mutating func findMatches(
        _ request: CatalogRequest, batch: WikiBatch, category: PassageCategory,
        length: PassageLengthSelection, excluding: Set<String>
    ) -> [String: Passage] {
        let pages = advance(request, with: batch)
        var matches: [String: Passage] = [:]
        var chapterRequests: [CatalogRequest] = []
        for page in pages.shuffled() {
            guard let edition = WikisourceEdition(page), edition.matchesCategory(category) else {
                continue
            }
            if let parentTitle = request.parentTitle {
                guard page.title == parentTitle else { continue }
                if !request.remainingChapterTitles.isEmpty {
                    queue.append(
                        .makeChapterRequest(
                            for: parentTitle, chapterTitles: request.remainingChapterTitles))
                }
                for chapter in pages.shuffled() where chapter.title != parentTitle {
                    if let match = edition.makePassage(in: category, chapter: chapter)?
                        .selectPassage(for: length, excluding: excluding)
                    {
                        matches[parentTitle] = match
                        revisits.append(
                            CatalogRequest(query: request.query, parentTitle: parentTitle))
                        break
                    }
                }
            } else if let match = edition.makePassage(in: category)?
                .selectPassage(for: length, excluding: excluding)
            {
                matches[page.title] = match
            } else if WikiPassageCatalog.chapterCategories.contains(category) {
                let chapterTitles = edition.chapters.shuffled()
                if !chapterTitles.isEmpty {
                    chapterRequests.append(
                        .makeChapterRequest(for: page.title, chapterTitles: chapterTitles))
                }
            }
        }
        queue.insert(contentsOf: chapterRequests, at: 0)
        if request.parentTitle == nil && !matches.isEmpty {
            revisits.append(CatalogRequest(query: .titles(Array(matches.keys))))
        }
        return matches
    }
}
