/// Supplies source texts before the practice length is applied.
protocol PassageProvider {
    /// Return nil when no eligible work is available. Throw if retrieval fails.
    func fetchPassage(in category: PassageCategory) async throws -> Passage?
}
