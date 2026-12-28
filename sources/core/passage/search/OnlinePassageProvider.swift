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
    /// - Parameter exclusions: The current exercise and any previews already shown.
    /// - Returns: A match, `noMatchYet` if more pages remain, or `exhausted` if none remain.
    /// - Throws: A cancellation error or an error fetching or decoding a page.
    mutating func findPassage(
        preferredCategories: Set<PassageCategory>, length: PassageLengthSelection,
        excluding exclusions: PassageExclusions
    ) async throws -> PassageSearchResult
}

/// Searches wiki sites and optional backup sources for one picker's filters.
/// Keeps directory positions between draws and revalidates revisited revisions.
struct OnlinePassageProvider: PassageProvider {
    let client: any MediaWikiClient
    let roots: [PassageCategory: [WikiQuery]]
    let requestLimit: Int
    let randomStart: Bool
    var categories: Set<PassageCategory> { Set(roots.keys) }

    private var backupSearch: GitHubPassageSearch?
    private var preferBackupUntil: ContinuousClock.Instant?
    private var directories: [PassageCategory: WikiDirectory] = [:]
    private var searchStartTime: ContinuousClock.Instant?

    /// Creates a provider with an independent search position for each category.
    ///
    /// - Parameter client: Fetches page revisions and continuation parameters from MediaWiki.
    /// - Parameter roots: The starting queries for each supported category.
    /// - Parameter requestLimit: The maximum number of requests per call to `findPassage`.
    /// - Parameter randomStart: Randomizes the initial category position or search sample.
    /// - Parameter backupSearch: Searches GitHub repositories when a wiki is unavailable.
    init(
        client: any MediaWikiClient = MediaWikiAPIClient(),
        roots: [PassageCategory: [WikiQuery]] = WikiSearchRules.queriesByCategory,
        requestLimit: Int = 8,
        randomStart: Bool = true,
        backupSearch: GitHubPassageSearch? = nil
    ) {
        self.client = client
        self.roots = roots
        self.requestLimit = requestLimit
        self.randomStart = randomStart
        self.backupSearch = backupSearch
    }

    /// Restarts discovery on the next draw with the same category queries.
    mutating func resetSearch() {
        directories.removeAll()
        searchStartTime = nil
    }

    /// Resumes the search, reserving some requests for other categories.
    ///
    /// Call again after `noMatchYet` to continue. A failed request leaves its page
    /// available for retry. Search progress expires ten minutes after the search starts.
    ///
    /// - Parameter preferredCategories: Categories to search first. An empty set includes all
    ///   supported categories in the first pass.
    /// - Parameter length: The required character count range, including for other categories.
    /// - Parameter exclusions: Texts to skip, including the current exercise and prior previews.
    /// - Returns: `found` with a matching passage, `noMatchYet` if the request or time limit
    ///   was reached with pages left to check, or `exhausted` if no pages remain.
    /// - Throws: A cancellation error or a source error if no reachable search can continue.
    mutating func findPassage(
        preferredCategories: Set<PassageCategory>, length: PassageLengthSelection,
        excluding exclusions: PassageExclusions
    ) async throws -> PassageSearchResult {
        try Task.checkCancellation()
        let now = ContinuousClock.now
        if searchStartTime == nil || now - (searchStartTime ?? now) > .seconds(600) {
            preferBackupUntil = nil
            backupSearch?.reset()
            searchStartTime = now
            directories = roots.mapValues { WikiDirectory(roots: $0, randomStart: randomStart) }
        }

        let selectedCategories =
            preferredCategories.isEmpty ? categories : preferredCategories.intersection(categories)
        let otherCategories = categories.subtracting(selectedCategories)
        // Allow two site attempts plus discovery and one volume in a mixed selection.
        let otherCategoryBudget = backupSearch?.hasMore(in: selectedCategories) == true ? 2 : 3
        let requestsForOtherCategories =
            otherCategories.isEmpty ? 0 : min(otherCategoryBudget, requestLimit / 2)
        var context = PassageSearchContext(remainingRequests: requestLimit, exclusions: exclusions)

        // After a successful switch, try another selection before waiting on either wiki.
        // A miss or a network change still allows the normal search in this same draw.
        if let preferBackupUntil, preferBackupUntil > now,
            let passage = try await searchBackupSources(
                in: selectedCategories, length: length, context: &context,
                reserving: max(0, requestLimit - 2))
        {
            return .found(passage)
        }

        let passes = [
            (selectedCategories, requestsForOtherCategories),
            (otherCategories, 0),
            (selectedCategories, 0),
        ]
        for (categoriesToSearch, reservedRequests) in passes {
            if let passage = try await searchWikis(
                in: categoriesToSearch, length: length, context: &context,
                reserving: reservedRequests)
            {
                return .found(passage)
            }
            if canSwitchSource(in: categoriesToSearch, context: context),
                let passage = try await searchBackupSources(
                    in: categoriesToSearch, length: length, context: &context,
                    reserving: reservedRequests)
            {
                preferBackupUntil = ContinuousClock.now + .seconds(30)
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
        in categoriesToSearch: Set<PassageCategory>, context: PassageSearchContext
    ) -> Bool {
        let affected = categoriesToSearch.filter {
            context.failedSites.contains(Self.site(for: $0))
        }
        return !context.backupSearchFailed && backupSearch?.hasMore(in: affected) == true
    }

    private static func site(for category: PassageCategory) -> WikiSite {
        category == .encyclopedia ? .wikipedia : .wikisource
    }

    private func searchOrder(in categoriesToSearch: Set<PassageCategory>) -> [PassageCategory] {
        let order = categoriesToSearch.shuffled()
        guard categoriesToSearch == categories && Bool.random() else {
            return order
        }
        let classical = WikiSearchRules.classicalCategories
        return order.filter { !classical.contains($0) } + order.filter { classical.contains($0) }
    }

    private mutating func searchWikis(
        in categoriesToSearch: Set<PassageCategory>, length: PassageLengthSelection,
        context: inout PassageSearchContext, reserving reservedRequests: Int
    ) async throws -> Passage? {
        while context.canRequest(reserving: reservedRequests) {
            let requestsBeforePass = context.remainingRequests
            let order = searchOrder(in: categoriesToSearch)
            for category in order where context.canRequest(reserving: reservedRequests) {
                let site = Self.site(for: category)
                guard !context.failedSites.contains(site), var directory = directories[category],
                    let request = directory.dequeueRequest()
                else {
                    continue
                }
                try Task.checkCancellation()
                context.remainingRequests -= 1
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
            if requestsBeforePass == context.remainingRequests
                || canSwitchSource(in: categoriesToSearch, context: context)
            {
                break
            }
        }
        return nil
    }

    private mutating func searchBackupSources(
        in categoriesToSearch: Set<PassageCategory>, length: PassageLengthSelection,
        context: inout PassageSearchContext, reserving reservedRequests: Int
    ) async throws -> Passage? {
        let affected = categoriesToSearch.filter {
            context.failedSites.isEmpty || context.failedSites.contains(Self.site(for: $0))
        }
        let order = backupSearch?.searchOrder(searchOrder(in: affected), length: length) ?? []
        // A successful read goes to the back of its queue. Do not download it again
        // just to improve the author ranking during the same draw.
        var requeuedByCategory: [PassageCategory: Int] = [:]
        var availableRequests = context.remainingRequests - reservedRequests
        defer { context.remainingRequests = availableRequests + reservedRequests }
        do {
            while availableRequests > 0 && !context.deadline.hasExpired() {
                let requestsBeforePass = availableRequests
                for category in order where availableRequests > 0 {
                    guard !context.deadline.hasExpired() else {
                        break
                    }
                    let requeuedCount =
                        context.bestMatch == nil ? 0 : requeuedByCategory[category, default: 0]
                    guard
                        let passage = try await backupSearch?.findNextPassage(
                            in: category, length: length, excluding: context.exclusions,
                            remainingRequests: &availableRequests, deadline: context.deadline,
                            skippingRequeued: requeuedCount)
                    else { continue }

                    try Task.checkCancellation()
                    requeuedByCategory[category, default: 0] += 1
                    context.consider(passage)
                    if context.hasBestPossibleMatch {
                        return context.bestMatch
                    }
                }
                if availableRequests == requestsBeforePass {
                    break
                }
            }
        } catch {
            try Task.checkCancellation()
            if error is CancellationError || (error as? URLError)?.code == .cancelled {
                throw error
            }
            context.backupSearchFailed = true
            context.failure = error
        }
        return context.bestMatch
    }
}
