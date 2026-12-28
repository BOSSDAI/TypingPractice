import Foundation

/// Shares request limits and source failures across all passes of one `findPassage` call.
struct PassageSearchContext {
    var remaining: Int
    var exclusions: PassageExclusions
    private(set) var oldestMatch: Passage?
    private var oldestIndex = -1
    let deadline = PassageSearchDeadline.after(.seconds(12))
    var failedSites: Set<WikiSite> = []
    var failure: Error?
    var alternativeFailed = false

    private(set) var bestMatch: Passage?
    private var bestPreference = (source: -1, author: -1)

    init(remaining: Int, exclusions: PassageExclusions) {
        self.remaining = remaining
        self.exclusions = exclusions
    }

    var hasUnseenSourceAndAuthor: Bool {
        bestPreference == (.max, .max)
    }

    /// Ranks fresh passages by work and author. Keep the oldest history match as a last resort.
    ///
    /// - Parameter passage: A candidate that already passed the mandatory exclusions.
    mutating func consider(_ passage: Passage) {
        let fingerprint = passage.fingerprint
        if let index = exclusions.recentIndex(of: fingerprint) {
            exclusions.exclude(fingerprint)
            if index > oldestIndex {
                oldestIndex = index
                oldestMatch = passage
            }
            return
        }
        let preference = exclusions.preference(for: fingerprint)
        if preference > bestPreference {
            bestPreference = preference
            bestMatch = passage
        }
    }

    /// Checks both the time limit and the requests reserved for fallback categories.
    func canRequest(reserving reserve: Int) -> Bool {
        remaining > reserve && !deadline.hasExpired()
    }
}
