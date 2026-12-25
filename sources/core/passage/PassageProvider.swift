enum PassageSearchResult {
    case found(Passage)
    case exhausted
}

protocol PassageProvider {
    var categories: Set<PassageCategory> { get }

    func findPassage(
        preferredCategories: Set<PassageCategory>, length: PassageLengthSelection,
        excluding excludedTexts: Set<String>
    ) async throws -> PassageSearchResult
}

struct WikiPassageProvider: PassageProvider {
    var client: any MediaWikiClient = MediaWikiAPIClient()
    let categories: Set<PassageCategory> = [.classicalProse]

    func findPassage(
        preferredCategories: Set<PassageCategory>, length: PassageLengthSelection,
        excluding excludedTexts: Set<String>
    ) async throws -> PassageSearchResult {
        try Task.checkCancellation()
        let batch = try await client.fetchBatch(.category("記"), on: .wikisource, after: [:])
        for page in batch.pages.shuffled() {
            try Task.checkCancellation()
            if let match = WikisourceEdition(page)?.makePassage(in: .classicalProse)?
                .selectPassage(for: length, excluding: excludedTexts)
            {
                return .found(match)
            }
        }
        return .exhausted
    }
}
