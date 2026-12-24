/// Selects a reviewed work and verifies the page revision before loading practice text.
struct WikisourcePassageProvider: PassageProvider {
    private let wikisourceClient: any WikisourceClient

    /// Creates a provider for reviewed Wikisource works.
    ///
    /// - Parameter wikisourceClient: The revision source. Defaults to the Chinese Wikisource API.
    init(wikisourceClient: any WikisourceClient = WikisourceAPIClient()) {
        self.wikisourceClient = wikisourceClient
    }

    /// Checks the first reviewed work in the category against its pinned page revision.
    ///
    /// - Parameter category: The practice category used to select a reviewed work.
    /// - Returns: The complete passage, or `nil` if the category has no reviewed work,
    ///   the revision fails verification, or the body is empty.
    /// - Throws: An error if the revision cannot be retrieved, decoded, or parsed.
    func fetchPassage(in category: PassageCategory) async throws -> Passage? {
        let works = WikisourceWork.reviewedWorks
        guard let work = works.first(where: { $0.category == category }) else {
            return nil
        }

        let pageRevision = try await wikisourceClient.fetchPageRevision(id: work.revisionID)
        guard pageRevision.id == work.revisionID, pageRevision.title == work.title,
            pageRevision.contentModel == "wikitext"
        else {
            return nil
        }
        return try work.makePassage(from: pageRevision.source, sourceURL: pageRevision.permalink)
    }
}
