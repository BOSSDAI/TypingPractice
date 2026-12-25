/// Supplies eligible works or natural excerpts within a single practice category.
protocol PassageProvider {
    /// A nil length requests a whole work. Return nil for no match and throw on retrieval failure.
    func fetchPassage(in category: PassageCategory, length: PassageLengthSelection?) async throws
        -> Passage?
}

extension PassageProvider {
    /// Tries categories in random order and stops at the first matching work.
    ///
    /// - Parameter preferredCategories: Categories to try before falling back to the others.
    /// - Parameter length: The same character interval applies to every category.
    /// - Returns: A passage in its actual category, or `nil` if no category has a match.
    /// - Throws: A cancellation or retrieval error if the search cannot finish.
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

    /// With all categories selected, give modern writing extra chances to appear first.
    ///
    /// - Parameter preferredCategories: The user's selection, with an empty set treated as all.
    /// - Returns: Each category once, with fallback categories last.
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
