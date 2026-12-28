import Foundation

enum PassageSearchResult {
    case found(Passage)
    case noMatchYet
    case exhausted
}

protocol PassageProvider {
    /// The categories this provider can search.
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
        excluding excludedTexts: PassageExclusions
    ) async throws -> PassageSearchResult
}

/// A value snapshot belongs to one set of filters in one picker. Keep only directory
/// positions and titles between draws. Revalidate the revision even on a revisit.
struct WikiPassageProvider: PassageProvider {
    let client: any MediaWikiClient
    let roots: [PassageCategory: [WikiQuery]]
    let requestLimit: Int
    let randomStart: Bool
    var categories: Set<PassageCategory> { Set(roots.keys) }

    private var alternative: IndependentPassageSearch?
    private var preferAlternativeUntil: ContinuousClock.Instant?
    private var directories: [PassageCategory: WikiDirectory] = [:]
    private var searchStartTime: ContinuousClock.Instant?

    /// Creates a provider with an independent search position for each category.
    ///
    /// - Parameter client: Fetches page revisions and continuation parameters from MediaWiki.
    /// - Parameter roots: The starting queries for each supported category.
    /// - Parameter requestLimit: The maximum number of requests per call to `findPassage`.
    /// - Parameter randomStart: Randomizes the initial category position or search sample.
    /// - Parameter alternative: Category-specific catalogs for unavailable wiki sites.
    init(
        client: any MediaWikiClient = MediaWikiAPIClient(),
        roots: [PassageCategory: [WikiQuery]] = WikiPassageCatalog.queriesByCategory,
        requestLimit: Int = 8,
        randomStart: Bool = true,
        alternative: IndependentPassageSearch? = nil
    ) {
        self.client = client
        self.roots = roots
        self.requestLimit = requestLimit
        self.randomStart = randomStart
        self.alternative = alternative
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
    /// - Throws: A cancellation error or a source error if no reachable search can continue.
    mutating func findPassage(
        preferredCategories: Set<PassageCategory>, length: PassageLengthSelection,
        excluding excludedTexts: PassageExclusions
    ) async throws -> PassageSearchResult {
        try Task.checkCancellation()
        let now = ContinuousClock.now
        if searchStartTime == nil || now - (searchStartTime ?? now) > .seconds(600) {
            preferAlternativeUntil = nil
            alternative?.reset()
            searchStartTime = now
            directories = roots.mapValues { WikiDirectory(roots: $0, randomStart: randomStart) }
        }

        let selected =
            preferredCategories.isEmpty ? categories : preferredCategories.intersection(categories)
        let fallback = categories.subtracting(selected)
        // Allow two site attempts plus discovery and one volume in a mixed selection.
        let fallbackBudget = alternative?.hasMore(in: selected) == true ? 2 : 3
        let reserve = fallback.isEmpty ? 0 : min(fallbackBudget, requestLimit / 2)
        var context = PassageSearchContext(remaining: requestLimit, exclusions: excludedTexts)
        // After a successful switch, try another selection before waiting on either wiki.
        // A miss or a network change still allows the normal search in this same draw.
        if let preferAlternativeUntil, preferAlternativeUntil > now,
            let passage = try await searchAlternative(
                in: selected, length: length, context: &context, reserve: max(0, requestLimit - 2))
        {
            return .found(passage)
        }
        for (group, floor) in [(selected, reserve), (fallback, 0), (selected, 0)] {
            if let passage = try await searchWikis(
                in: group, length: length, context: &context, reserve: floor)
            {
                return .found(passage)
            }
            if canSwitchSource(in: group, context: context),
                let passage = try await searchAlternative(
                    in: group, length: length, context: &context, reserve: floor)
            {
                preferAlternativeUntil = ContinuousClock.now + .seconds(30)
                return .found(passage)
            }
        }

        if let previous = context.leastRecentlyLoadedMatch {
            return .found(previous)
        }
        if directories.contains(where: { category, directory in
            directory.hasMore && !context.failedSites.contains(Self.site(for: category))
        }) {
            return .noMatchYet
        }
        if canSwitchSource(in: categories, context: context) {
            return .noMatchYet
        }
        if let error = context.failure {
            throw error
        }
        return .exhausted
    }

    private func canSwitchSource(
        in group: Set<PassageCategory>, context: PassageSearchContext
    ) -> Bool {
        let affected = group.filter { context.failedSites.contains(Self.site(for: $0)) }
        return !context.alternativeFailed && alternative?.hasMore(in: affected) == true
    }

    private static func site(for category: PassageCategory) -> WikiSite {
        category == .encyclopedia ? .wikipedia : .wikisource
    }

    private func searchOrder(in group: Set<PassageCategory>) -> [PassageCategory] {
        let order = group.shuffled()
        guard group == categories && Bool.random() else {
            return order
        }
        let classical = WikiPassageCatalog.classicalCategories
        return order.filter { !classical.contains($0) } + order.filter { classical.contains($0) }
    }

    private mutating func searchWikis(
        in group: Set<PassageCategory>, length: PassageLengthSelection,
        context: inout PassageSearchContext, reserve: Int
    ) async throws -> Passage? {
        while context.canRequest(reserving: reserve) {
            let before = context.remaining
            for category in searchOrder(in: group) where context.canRequest(reserving: reserve) {
                let site = Self.site(for: category)
                guard !context.failedSites.contains(site), var directory = directories[category],
                    let request = directory.dequeueRequest()
                else {
                    continue
                }
                try Task.checkCancellation()
                context.remaining -= 1
                let batch: WikiBatch
                do {
                    batch = try await context.deadline.perform { [client] in
                        try await client.fetchBatch(request.query, on: site, after: request.cursor)
                    }
                } catch {
                    try Task.checkCancellation()
                    if error is CancellationError || (error as? URLError)?.code == .cancelled {
                        throw error
                    }
                    // Only this copy dequeued the page. Retry the same cursor on the next draw.
                    context.failedSites.insert(site)
                    context.failure = error
                    continue
                }
                try Task.checkCancellation()
                let matches = try await directory.findMatches(
                    request, batch: batch, category: category, length: length,
                    excluding: context.exclusions)
                directories[category] = directory
                for match in matches.values.shuffled() {
                    context.consider(match)
                    if context.hasBestPossibleMatch {
                        return context.bestMatch
                    }
                }
            }
            // Give other selected categories one chance before repeating a source or author.
            // Never lose a fresh excerpt to a fallback category or another round of paging.
            if let bestMatch = context.bestMatch {
                return bestMatch
            }
            // Switch before spending the remaining requests on another wiki's continuation.
            if before == context.remaining || canSwitchSource(in: group, context: context) {
                break
            }
        }
        return nil
    }

    private mutating func searchAlternative(
        in group: Set<PassageCategory>, length: PassageLengthSelection,
        context: inout PassageSearchContext, reserve: Int
    ) async throws -> Passage? {
        let affected = group.filter {
            context.failedSites.isEmpty || context.failedSites.contains(Self.site(for: $0))
        }
        let order = alternative?.searchOrder(searchOrder(in: affected), length: length) ?? []
        // A successful read goes to the back of its queue. Do not download it again
        // just to improve the author ranking during the same draw.
        var requeued: [PassageCategory: Int] = [:]
        var budget = context.remaining - reserve
        defer { context.remaining = budget + reserve }
        do {
            while budget > 0 && !context.deadline.hasExpired() {
                let before = budget
                for category in order where budget > 0 {
                    guard !context.deadline.hasExpired() else {
                        break
                    }
                    let skipped = context.bestMatch == nil ? 0 : requeued[category, default: 0]
                    guard
                        let passage = try await alternative?.findNextPassage(
                            in: category, length: length, excluding: context.exclusions,
                            remaining: &budget, deadline: context.deadline,
                            skippingRequeued: skipped)
                    else { continue }

                    try Task.checkCancellation()
                    requeued[category, default: 0] += 1
                    context.consider(passage)
                    if context.hasBestPossibleMatch {
                        return context.bestMatch
                    }
                }
                if budget == before {
                    break
                }
            }
        } catch {
            try Task.checkCancellation()
            if error is CancellationError || (error as? URLError)?.code == .cancelled {
                throw error
            }
            context.alternativeFailed = true
            context.failure = error
        }
        return context.bestMatch
    }
}
