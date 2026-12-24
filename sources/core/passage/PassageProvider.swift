/// Supplies source texts before the practice length is applied.
protocol PassageProvider {
    /// Returns `nil` when no passage qualifies and throws if retrieval fails.
    func fetchPassage(in category: PassageCategory) async throws -> Passage?
}
