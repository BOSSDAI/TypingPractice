import Foundation

/// Tracks pagination, chapter discovery and revisits for one wiki category.
nonisolated struct WikiDirectory {
    struct Request: Hashable {
        let query: WikiQuery
        var cursor = WikiCursor()
        var parentTitle: String?
        var remainingChapterTitles: [String] = []

        /// Builds a request for a work and its next batch of chapters.
        ///
        /// - Parameter parentTitle: The page that supplies the edition's credits and chapter links.
        /// - Parameter chapterTitles: Linked chapter titles in the order to check them.
        /// - Returns: A request for the parent and up to three chapters, with the remaining
        ///   titles saved for later requests.
        static func makeChapterRequest(for parentTitle: String, chapterTitles: [String])
            -> Request
        {
            let chapterBatchSize = 3
            return Request(
                query: .titles([parentTitle] + chapterTitles.prefix(chapterBatchSize)),
                parentTitle: parentTitle,
                remainingChapterTitles: Array(chapterTitles.dropFirst(chapterBatchSize)))
        }
    }

    private var queue: [Request] = []
    private var visited: Set<Request> = []
    private var seenTitles: Set<String> = []
    private var revisits: [Request] = []

    var hasMore: Bool { !queue.isEmpty || !revisits.isEmpty }

    /// Queues each distinct starting query once in random order.
    ///
    /// - Parameter roots: The starting queries for one practice category.
    /// - Parameter randomStart: Whether to start with a random category key or search sample.
    init(roots: [WikiQuery], randomStart: Bool) {
        for root in roots.shuffled() {
            if randomStart, case .category = root {
                guard visited.insert(Request(query: root)).inserted else { continue }
                let startSortKeyPrefix = UnicodeScalar(Int.random(in: 0x4E00...0x9FFF))!
                let cursor = WikiCursor(startSortKeyPrefix: String(startSortKeyPrefix))
                enqueue(Request(query: root, cursor: cursor))
            } else if randomStart, case .search = root {
                enqueue(Request(query: root, cursor: .randomSample))
            } else {
                enqueue(Request(query: root))
            }
        }
    }

    private mutating func enqueue(_ request: Request) {
        if visited.insert(request).inserted { queue.append(request) }
    }

    /// Removes the next request, prioritizing new searches over revisits.
    ///
    /// - Returns: The next queued request, or `nil` when both queues are empty.
    mutating func dequeueRequest() -> Request? {
        if !queue.isEmpty { return queue.removeFirst() }
        return revisits.isEmpty ? nil : revisits.removeFirst()
    }

    /// Records newly discovered titles and queues subcategories and subsequent pages.
    ///
    /// - Parameter request: The query and search position that produced the batch.
    /// - Parameter batch: The pages and continuation information returned by MediaWiki.
    /// - Returns: Previously unseen pages for a directory search. For an explicit title
    ///   request, returns the requested pages even if they were seen before.
    private mutating func advance(_ request: Request, with batch: WikiBatch) -> [WikiRevision] {
        if case .titles(let titles) = request.query {
            return batch.pages.filter { titles.contains($0.title) }
        }
        for name in batch.subcategories.shuffled() {
            enqueue(Request(query: .category(name)))
        }
        if let nextCursor = request.cursor.next(after: batch) {
            enqueue(Request(query: request.query, cursor: nextCursor))
        }
        return batch.pages.filter { seenTitles.insert($0.title).inserted }
    }

    /// Selects eligible passages from one batch and schedules follow-up requests.
    ///
    /// - Parameter request: The directory, chapter, or revisit request that produced the batch.
    /// - Parameter batch: The revisions and pagination information returned for the request.
    /// - Parameter category: The practice category that determines how to extract text.
    /// - Parameter length: The allowed character count after cleanup and conversion.
    /// - Parameter excluding: Practice and preview texts to skip.
    /// - Returns: At most one passage per work, keyed by the parent title for chapters.
    ///   An empty result can still leave requests queued.
    /// - Throws: `CancellationError` if cancellation is detected while checking pages.
    @concurrent
    mutating func findMatches(
        _ request: Request, batch: WikiBatch, category: PassageCategory,
        length: PassageLengthSelection, excluding: PassageExclusions
    ) async throws -> [String: Passage] {
        let pages = advance(request, with: batch)
        if let parentTitle = request.parentTitle {
            return try findChapterMatch(
                for: parentTitle, request: request, pages: pages, category: category,
                length: length, excluding: excluding)
        }

        var matches: [String: Passage] = [:]
        var chapterRequests: [Request] = []
        for page in pages.shuffled() {
            try Task.checkCancellation()
            if category == .encyclopedia {
                matches[page.title] = page.encyclopediaEntry(length: length, excluding: excluding)
                continue
            }
            guard let edition = WikisourceEdition(page), edition.isCandidate(for: category) else {
                continue
            }
            if let match = edition.selectPassage(
                in: category, length: length, excluding: excluding)
            {
                matches[page.title] = match
                continue
            }

            guard WikiPassageCatalog.chapterCategories.contains(category) else { continue }
            let chapterTitles = edition.chapters.shuffled()
            guard !chapterTitles.isEmpty else { continue }
            chapterRequests.append(
                .makeChapterRequest(for: page.title, chapterTitles: chapterTitles))
        }

        // Try newly discovered books before paging further or revisiting earlier matches.
        queue.insert(contentsOf: chapterRequests, at: 0)
        if !matches.isEmpty {
            revisits.append(Request(query: .titles(Array(matches.keys))))
        }
        return matches
    }

    /// Recheck the parent edition before using its credits for a linked chapter.
    private mutating func findChapterMatch(
        for parentTitle: String, request: Request, pages: [WikiRevision],
        category: PassageCategory, length: PassageLengthSelection, excluding: PassageExclusions
    ) throws -> [String: Passage] {
        try Task.checkCancellation()
        guard let parent = pages.first(where: { $0.title == parentTitle }),
            let edition = WikisourceEdition(parent), edition.isCandidate(for: category)
        else { return [:] }

        // Keep unsearched chapters queued even when this batch yields a match.
        if !request.remainingChapterTitles.isEmpty {
            queue.append(
                .makeChapterRequest(for: parentTitle, chapterTitles: request.remainingChapterTitles)
            )
        }

        for chapter in pages.shuffled() where chapter.title != parentTitle {
            try Task.checkCancellation()
            let match =
                category == .dailyConversation
                ? edition.conversation(in: chapter, length: length, excluding: excluding)
                : edition.makePassage(in: category, chapter: chapter)?
                    .selectPassage(for: length, excluding: excluding)
            guard let match else { continue }
            revisits.append(Request(query: request.query, parentTitle: parentTitle))
            return [parentTitle: match]
        }
        return [:]
    }
}
