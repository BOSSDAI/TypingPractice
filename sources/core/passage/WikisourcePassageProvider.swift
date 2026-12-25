/// Selects a reviewed work and verifies the page revision before loading practice text.
struct WikisourcePassageProvider: PassageProvider {
    private let wikisourceClient: any WikisourceClient
    private let reviewedWorks: [WikisourceWork]

    /// Creates a provider for reviewed Wikisource works.
    ///
    /// - Parameter wikisourceClient: The revision source. Defaults to the Chinese Wikisource API.
    /// - Parameter reviewedWorks: The works whose editions and usage rights have been checked.
    init(
        wikisourceClient: any WikisourceClient = WikisourceAPIClient(),
        reviewedWorks: [WikisourceWork] = WikisourceWork.reviewedWorks
    ) {
        self.wikisourceClient = wikisourceClient
        self.reviewedWorks = reviewedWorks
    }

    /// Tries works in random order so a long work gets the same chance as a short one.
    ///
    /// - Parameter category: The practice category to search.
    /// - Parameter length: The requested character interval, or `nil` to load a whole work.
    /// - Returns: The first eligible selection, or `nil` if no work fits.
    /// - Throws: A cancellation, retrieval, or parsing error.
    func fetchPassage(in category: PassageCategory, length: PassageLengthSelection? = nil) async throws
        -> Passage?
    {
        let works = reviewedWorks.filter { $0.category == category }
        for work in works.shuffled() {
            try Task.checkCancellation()
            guard let passage = try await fetchReviewedWork(work) else {
                continue
            }
            guard let length else {
                return passage
            }
            if let selection = passage.selectPassage(for: length) {
                return selection
            }
        }
        return nil
    }

    /// Verifies the revision before attaching the reviewed attribution to its body.
    ///
    /// - Parameter work: The reviewed work and the page revision to request.
    /// - Returns: The complete work, or `nil` if the revision or copyright notice fails verification.
    /// - Throws: An error if the page cannot be retrieved, decoded, or parsed.
    private func fetchReviewedWork(_ work: WikisourceWork) async throws -> Passage? {
        let pageRevision = try await wikisourceClient.fetchPageRevision(id: work.revisionID)
        guard pageRevision.id == work.revisionID, pageRevision.title == work.title,
            pageRevision.contentModel == "wikitext"
        else {
            return nil
        }
        return try work.makePassage(from: pageRevision.source, sourceURL: pageRevision.permalink)
    }
}
