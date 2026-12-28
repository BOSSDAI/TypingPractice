import Foundation

/// Keep directory references only. A failed read never consumes a candidate, and a
/// successful one returns to the end of its own category's queue for a later excerpt.
struct GitHubPassageSearch {
    private let download: GitHubCollection.Download
    private var queues: [PassageCategory: [PassageCandidate]] = [:]

    init() {
        let client = PassageHTTPClient(timeout: 10)
        download = { try await client.fetch($0) }
    }

    /// Searches the backup repositories using the supplied GitHub transport.
    ///
    /// - Parameter download: Loads a tree, a directory or a versioned file.
    init(download: @escaping GitHubCollection.Download) {
        self.download = download
    }

    /// Drops all directory snapshots and positions when the filters expire or change.
    mutating func reset() {
        queues.removeAll()
    }

    /// - Parameter categories: Categories permitted in this pass.
    /// - Returns: Whether any directory is undiscovered or has candidates left.
    func hasMore(in categories: Set<PassageCategory>) -> Bool {
        categories.contains { queues[$0]?.isEmpty != true }
    }

    /// Orders plausible matches before opening a new directory. No category is removed.
    ///
    /// - Parameters:
    ///   - categories: Categories in the current pass, in randomized order.
    ///   - length: The selected character interval.
    /// - Returns: A stable ordering within each priority group.
    func searchOrder(_ categories: [PassageCategory], length: PassageLengthSelection)
        -> [PassageCategory]
    {
        func priority(_ category: PassageCategory) -> Int {
            if queues[category]?.isEmpty == false {
                return 0
            }
            switch (length.range.upperBound, category) {
            case (50, .classicalPoetry), (50, .quotation), (100, .dailyConversation),
                (150, .encyclopedia):
                return 1
            case (201..., .chineseFiction), (201..., .chineseProse), (201..., .classicalProse),
                (201...1000, .foreignFiction), (201...1000, .foreignProse):
                return 1
            default:
                return 2
            }
        }
        return categories.sorted { priority($0) < priority($1) }
    }

    /// Checks one candidate, accounting for the directory and body requests separately.
    ///
    /// - Parameters:
    ///   - category: Selected or fallback category.
    ///   - length: Character interval shared by all sources.
    ///   - excluding: Selections already displayed or in use.
    ///   - remainingRequests: Requests left for this pass.
    ///   - deadline: The time limit shared with the primary source and earlier candidates.
    ///   - skippingRequeued: Successful reads already compared in this pass.
    /// - Returns: One eligible selection or nil if another candidate is required.
    /// - Throws: Network, decoding and cancellation errors.
    mutating func findNextPassage(
        in category: PassageCategory, length: PassageLengthSelection,
        excluding: PassageExclusions, remainingRequests: inout Int,
        deadline: PassageSearchDeadline, skippingRequeued: Int = 0
    ) async throws -> Passage? {
        let fetch: GitHubCollection.Download = { [download] url in
            try await deadline.perform { try await download(url) }
        }
        if queues[category] == nil {
            let source = PassageCollection(category)
            // Do not spend the last requests opening a directory we cannot read.
            let firstReadCost = source == .wenshuoge ? 2 : 1
            guard remainingRequests >= source.discoveryCost + firstReadCost else {
                return nil
            }
            remainingRequests -= source.discoveryCost
            let discovered = try await source.discover(length: length, using: fetch)
            queues.merge(discovered) { existing, _ in existing }
        }
        guard let queue = queues[category], queue.count > skippingRequeued,
            let candidate = queue.last, remainingRequests >= candidate.readCost
        else {
            return nil
        }
        remainingRequests -= candidate.readCost
        let passage = try await candidate.select(
            in: category, length: length,
            excluding: excluding, using: fetch)
        try Task.checkCancellation()
        queues[category]?.removeLast()
        if passage != nil {
            queues[category]?.insert(candidate, at: 0)
        }
        return passage
    }
}
