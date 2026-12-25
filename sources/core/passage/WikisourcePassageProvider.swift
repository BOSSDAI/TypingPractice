/// Selects a reviewed work and verifies the page revision before loading practice text.
struct WikisourcePassageProvider: PassageProvider {
    private let wikisourceClient: any WikisourceClient
    private let reviewedWorks: [WikisourceWork]
    private let excludedTexts: Set<String>

    /// Creates a provider for reviewed Wikisource works.
    ///
    /// - Parameter wikisourceClient: The client that fetches page revisions from Wikisource.
    /// - Parameter reviewedWorks: Works whose versions and usage rights we checked.
    /// - Parameter excludedTexts: The current practice text and any previews already shown.
    init(
        wikisourceClient: any WikisourceClient = WikisourceAPIClient(),
        reviewedWorks: [WikisourceWork] = WikisourceWork.reviewedWorks,
        excludedTexts: Set<String> = []
    ) {
        self.wikisourceClient = wikisourceClient
        self.reviewedWorks = reviewedWorks
        self.excludedTexts = excludedTexts
    }

    /// Tries works in random order so a long work gets the same chance as a short one.
    ///
    /// - Parameter category: The practice category to search.
    /// - Parameter length: The selected character range, or `nil` for a whole work.
    /// - Returns: The first matching passage, or `nil` if none fits.
    /// - Throws: An error if the request is canceled or the page cannot be loaded or read.
    func fetchPassage(in category: PassageCategory, length: PassageLengthSelection? = nil)
        async throws
        -> Passage?
    {
        let works = reviewedWorks.filter { $0.category == category }
        for work in works.shuffled() {
            try Task.checkCancellation()
            if let length, !work.canMatch(length) {
                continue
            }
            guard let passage = try await fetchReviewedWork(work) else {
                continue
            }
            guard let length else {
                return passage
            }
            if let selection = passage.selectPassage(for: length, excluding: excludedTexts) {
                return selection
            }
        }
        return nil
    }

    /// Checks the page version before adding the source and author credits.
    ///
    /// - Parameter work: The reviewed work and the page revision to request.
    /// - Returns: The whole work, or `nil` if the page version or copyright notice does not match.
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
