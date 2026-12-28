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
    /// - Parameter preferredCategories: Categories to try first. An empty set allows all.
    /// - Parameter length: The character count range to use even when trying other categories.
    /// - Parameter exclusions: The current exercise and any previews already shown.
    /// - Returns: A match, `noMatchYet` if more pages remain, or `exhausted` if none remain.
    /// - Throws: A cancellation error or an error fetching or decoding a page.
    mutating func findPassage(
        preferredCategories: Set<PassageCategory>, length: PassageLengthSelection,
        excluding exclusions: PassageExclusions
    ) async throws -> PassageSearchResult
}
