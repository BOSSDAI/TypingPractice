/// Finds whole works or excerpts in one category.
protocol PassageProvider {
    /// Pass `nil` for a whole work. Return `nil` for no match. Throw if the request fails.
    func fetchPassage(in category: PassageCategory, length: PassageLengthSelection?) async throws
        -> Passage?
}

extension PassageProvider {
    /// Tries categories in random order and stops at the first matching work.
    ///
    /// - Parameter preferredCategories: The categories to try first.
    /// - Parameter length: The character range to use for every category.
    /// - Returns: A passage in its actual category, or `nil` if no category has a match.
    /// - Throws: An error if the search is canceled or the page cannot be loaded.
    func fetchRandomPassage(
        preferredCategories: Set<PassageCategory> = Set(PassageCategory.allCases),
        length: PassageLengthSelection
    ) async throws -> Passage? {
        for category in categoryOrder(preferring: preferredCategories) {
            try Task.checkCancellation()
            if let passage = try await fetchPassage(in: category, length: length) {
                return passage
            }
        }
        return nil
    }

    /// When all categories are selected, try modern writing first more often.
    ///
    /// - Parameter preferredCategories: The selected categories. An empty set means all categories.
    /// - Returns: Each category once, with the user's choices first.
    private func categoryOrder(preferring preferredCategories: Set<PassageCategory>) -> [PassageCategory] {
        let categories = PassageCategory.allCases.shuffled()
        var preferred = preferredCategories
        if preferred.isEmpty || preferred.count == categories.count {
            preferred = Set(categories)
            if Bool.random() {
                preferred.subtract([.classicalPoetry, .classicalProse])
            }
        }
        return categories.filter { preferred.contains($0) }
            + categories.filter { !preferred.contains($0) }
    }
}
