import Foundation

nonisolated enum PassageCollection {
    case classics, wenshuoge, translations, glossary

    /// Maps each category to the collection searched during a wiki outage.
    ///
    /// - Parameter category: The requested exercise type.
    init(_ category: PassageCategory) {
        switch category {
        case .classicalPoetry, .classicalProse: self = .classics
        case .chineseFiction, .chineseProse, .dailyConversation, .quotation: self = .wenshuoge
        case .foreignFiction, .foreignProse: self = .translations
        case .encyclopedia: self = .glossary
        }
    }

    var discoveryCost: Int {
        switch self {
        case .classics, .glossary: 3
        case .wenshuoge, .translations: 2
        }
    }

    /// Reads one collection and builds separate queues for its supported categories.
    ///
    /// - Parameters:
    ///   - length: The requested interval, used only to skip clearly undersized volumes.
    ///   - download: Transport for the collection's versioned directory.
    /// - Returns: Candidate queues containing file references, never cached bodies.
    /// - Throws: Network, cancellation and decoding errors.
    @concurrent
    func discover(length: PassageLengthSelection, using download: GitHubRepository.Download)
        async throws -> [PassageCategory: [PassageCandidate]]
    {
        switch self {
        case .classics:
            let volumes = try await ChinesePoetrySource.discoverVolumes(using: download).shuffled()
            let eligible = volumes.filter {
                ($0.byteCount ?? Int.max) >= 3 * length.range.lowerBound
            }
            return [
                .classicalPoetry: eligible.filter { $0.category == .classicalPoetry }.map(
                    PassageCandidate.volume),
                .classicalProse: eligible.filter { $0.category == .classicalProse }.map(
                    PassageCandidate.volume),
            ]
        case .wenshuoge:
            let books = try await WenshuogeBook.discover(using: download).shuffled()
            let fiction = books.filter { $0.genre == .chineseFiction }
            let dialogue = fiction.filter { $0.hasDialogue }
            return [
                .chineseFiction: fiction.map(PassageCandidate.book),
                .chineseProse: books.filter { $0.genre == .chineseProse }.map(
                    PassageCandidate.book),
                .dailyConversation: (fiction.filter { !$0.hasDialogue } + dialogue).map(
                    PassageCandidate.book),
                .quotation: books.map(PassageCandidate.book),
            ]
        case .translations:
            let stories = try await TranslatedStory.discover(using: download)
                .filter { ($0.file.size ?? Int.max) >= length.range.lowerBound * 3 }
                .shuffled()
            return [
                .foreignFiction: stories.map(PassageCandidate.story),
                .foreignProse: stories.sorted { $0.proseHint < $1.proseHint }.map(
                    PassageCandidate.story),
            ]
        case .glossary:
            return [
                .encyclopedia: try await GlossaryEntry.discover(using: download).shuffled()
                    .map(PassageCandidate.definition)
            ]
        }
    }
}

nonisolated enum PassageCandidate {
    case volume(ChinesePoetrySource.VolumeReference)
    case book(WenshuogeBook)
    case story(TranslatedStory)
    case definition(GlossaryEntry)

    var readCost: Int {
        if case .book = self {
            return 2
        }
        return 1
    }

    /// Retrieves the selected edition and checks the actual text against both filters.
    ///
    /// - Parameters:
    ///   - category: Required genre or structured exercise type.
    ///   - length: Required interval after simplification.
    ///   - excluding: Text and source ranges already shown.
    ///   - download: Transport for this version of the work.
    /// - Returns: A matching selection or nil when the edition cannot supply one.
    /// - Throws: Network, cancellation and decoding errors.
    @concurrent
    func select(
        in category: PassageCategory, length: PassageLengthSelection,
        excluding: PassageExclusions, using download: GitHubRepository.Download
    ) async throws -> Passage? {
        switch self {
        case .volume(let volume):
            let volumeData = try await volume.fetchVolumeData(using: download)
            let edition = ChinesePoetryEdition(volume: volume, volumeData: volumeData)
            return try await edition.selectPassage(for: length, excluding: excluding)
        case .book(let book):
            guard let (archive, url) = try await book.fetch(using: download) else {
                return nil
            }
            return try book.select(
                in: archive, url: url, category: category,
                length: length, excluding: excluding)
        case .story(let story):
            let data = try await TranslatedStory.repository.fetchBlob(
                story.file.sha, using: download)
            guard let text = String(data: data, encoding: .utf8),
                let passage = story.passage(from: text), passage.category == category
            else {
                return nil
            }
            return passage.selectPassage(for: length, excluding: excluding)
        case .definition(let topic):
            let paragraphs = try await topic.fetchDefinitions(using: download)
            return paragraphs.compactMap { $0.selectPassage(for: length, excluding: excluding) }
                .randomElement()
        }
    }
}
