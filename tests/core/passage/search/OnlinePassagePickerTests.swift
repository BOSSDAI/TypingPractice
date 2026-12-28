import Foundation
import Testing

@testable import TypingPractice

@MainActor
final class OnlinePassagePickerTests {
    private let suiteName = "OnlinePassagePickerTests.\(UUID().uuidString)"
    private let provider = PassageProviderStub()

    deinit {
        UserDefaults(suiteName: suiteName)?.removePersistentDomain(forName: suiteName)
    }

    @Test("The preview and scored exercise use the same simplified quotation marks")
    func practicePreviewedQuotation() async throws {
        provider.poemText = "他說：「她說『好』。」"
        let expected = "他说：“她说‘好’。”"
        let picker = try makePicker()
        picker.selectCategories([.classicalPoetry])
        picker.selectLength(50)

        await picker.loadPreview()
        let session = PracticeSession(passage: try #require(picker.confirmPreview()))
        session.updateCommittedText(expected)

        #expect(picker.previewPassage?.text == expected)
        #expect(session.passage == picker.previewPassage)
        #expect(session.correctCharacterCount == expected.count)
    }

    @Test("Only confirming a preview records the exercise and its character range")
    func recordConfirmedPassage() async throws {
        let picker = try makePicker(currentPassageText: provider.poemText)
        let settings = try #require(UserDefaults(suiteName: suiteName))
        let recent = RecentPassages(defaults: settings)
        picker.selectLength(50)

        await picker.loadPreview()

        #expect(recent.fingerprints.isEmpty)

        let passage = try #require(picker.confirmPreview())

        #expect(recent.fingerprints == [passage.fingerprint])
        #expect(recent.fingerprints.first?.position?.range == 0..<40)
    }

    @Test("Reloading moves a selection to the front of the last ten distinct passages")
    func limitRecentPassages() throws {
        let settings = try #require(UserDefaults(suiteName: suiteName))
        let recent = RecentPassages(defaults: settings)
        let passages = (0...10).map { Passage(text: String($0)) }
        passages.forEach { recent.record($0) }

        recent.record(passages[1])

        #expect(recent.fingerprints.count == 10)
        #expect(recent.fingerprints.first == passages[1].fingerprint)
        #expect(recent.fingerprints.last == passages[2].fingerprint)
        #expect(!recent.fingerprints.contains(passages[0].fingerprint))
    }

    @Test("Reopening the picker restores the last valid length and categories")
    func restorePreferences() throws {
        let picker = try makePicker()

        #expect(picker.selectedCharacterLimit == 500)
        #expect(picker.availableCategories == [.classicalProse, .classicalPoetry])
        #expect(picker.selectedCategories == picker.availableCategories)

        picker.selectLength(3_000)
        picker.selectLength(3_050)
        picker.selectCategories([.classicalPoetry, .quotation])

        let reopenedPicker = try makePicker()

        #expect(reopenedPicker.selectedCharacterLimit == 3_000)
        #expect(reopenedPicker.selectedCategories == [.classicalPoetry])
        #expect(reopenedPicker.previewPassage == nil)

        reopenedPicker.selectCategories(reopenedPicker.availableCategories)

        let resetPicker = try makePicker()

        #expect(resetPicker.selectedCategories == resetPicker.availableCategories)
    }

    @Test("Clearing all categories blocks requests without erasing the last valid preference")
    func clearCategories() async throws {
        let picker = try makePicker()
        picker.selectCategories([.classicalProse])

        picker.selectCategories([])
        await picker.loadPreview()

        #expect(provider.requestedCategories.isEmpty)
        #expect(picker.previewPassage == nil)

        let reopenedPicker = try makePicker()

        #expect(reopenedPicker.selectedCategories == [.classicalProse])
    }

    @Test("An empty result does not widen the interval and fallback keeps the preferred category")
    func fallBackWithinInterval() async throws {
        let picker = try makePicker()
        picker.selectCategories([.classicalPoetry])

        await picker.loadPreview()

        #expect(picker.searchState == .exhausted)
        #expect(picker.previewPassage == nil)

        picker.selectLength(100)
        await picker.loadPreview()

        let previewPassage = try #require(picker.previewPassage)
        #expect(previewPassage.category == .classicalProse)
        #expect(previewPassage.characterCount == 70)
        #expect(!previewPassage.isExcerpt)
        #expect(picker.selectedCategories == [.classicalPoetry])
        #expect(picker.selectedCharacterLimit == 100)
    }

    @Test("Another draw skips the current exercise and every preview until the filter changes")
    func drawDistinctExcerpts() async throws {
        let picker = try makePicker(currentPassageText: provider.poemText)
        picker.selectLength(50)

        await picker.loadPreview()

        let firstPreview = try #require(picker.previewPassage)
        #expect(firstPreview.characterCount == 40)
        #expect(firstPreview.isExcerpt)

        picker.requestAnotherPassage()
        await picker.loadPreview()

        let secondPreview = try #require(picker.previewPassage)
        #expect(secondPreview.characterCount == 30)
        #expect(secondPreview.metadata == firstPreview.metadata)

        picker.requestAnotherPassage()
        await picker.loadPreview()

        #expect(picker.searchState == .exhausted)
        #expect(picker.previewPassage == secondPreview)

        picker.selectLength(100)

        #expect(picker.previewPassage == nil)

        picker.selectLength(50)
        await picker.loadPreview()

        #expect(picker.previewPassage == firstPreview)
    }

    @Test("A failed draw keeps the last preview and retry can still find a different one")
    func retryRequest() async throws {
        let picker = try makePicker()
        picker.selectLength(50)
        picker.selectCategories([.classicalPoetry])

        await picker.loadPreview()

        let firstPreview = try #require(picker.previewPassage)
        #expect(firstPreview.text == provider.poemText)

        provider.isOffline = true

        picker.requestAnotherPassage()
        await picker.loadPreview()

        #expect(picker.searchState == .failed)
        #expect(picker.previewPassage == firstPreview)

        provider.isOffline = false

        picker.requestAnotherPassage()
        await picker.loadPreview()

        #expect(picker.searchState == .foundMatch)
        #expect(picker.previewPassage?.category == .classicalProse)
    }

    @Test("Changing the filters keeps an old response from replacing the preview")
    func ignoreStaleResponse() async throws {
        let picker = try makePicker()
        picker.selectLength(50)
        provider.searchHandler = { [weak picker] in picker?.selectLength(100) }

        await picker.loadPreview()

        #expect(picker.searchState == .searching)
        #expect(picker.previewPassage == nil)

        provider.searchHandler = nil

        await picker.loadPreview()

        #expect(picker.previewPassage?.characterCount == 70)

        picker.selectCategories([.classicalPoetry])

        #expect(picker.previewPassage == nil)
    }

    /// Creates a picker that shares saved settings only with other pickers in this test.
    ///
    /// - Parameter currentPassageText: The practice text to skip when choosing a preview.
    /// - Returns: A picker with a short poem and a two-sentence work of prose.
    /// - Throws: A test failure if the test settings cannot be opened.
    private func makePicker(currentPassageText: String = "") throws -> OnlinePassagePicker {
        let userDefaults = try #require(UserDefaults(suiteName: suiteName))
        return OnlinePassagePicker(
            currentPassageText: currentPassageText, userDefaults: userDefaults, provider: provider)
    }
}

@MainActor
private final class PassageProviderStub: PassageProvider {
    let categories: Set<PassageCategory> = [.classicalPoetry, .classicalProse]
    var poemText = "山静。\n水清。"
    var requestedCategories: [Set<PassageCategory>] = []
    var isOffline = false
    var searchHandler: (() -> Void)?

    func resetSearch() {}

    func findPassage(
        preferredCategories: Set<PassageCategory>, length: PassageLengthSelection,
        excluding exclusions: PassageExclusions
    ) async throws -> PassageSearchResult {
        requestedCategories.append(preferredCategories)
        searchHandler?()
        if isOffline { throw URLError(.notConnectedToInternet) }
        let proseText =
            String(repeating: "山", count: 39) + "。" + String(repeating: "水", count: 29) + "。"
        let metadata = PassageMetadata(
            title: "作品", author: "作者", translator: nil, publicationDate: nil,
            url: try #require(URL(string: "https://example.org")), license: "公有领域",
            licenseURL: nil, attribution: nil)
        for category in Array(preferredCategories) + categories.subtracting(preferredCategories) {
            let text = category == .classicalPoetry ? poemText : proseText
            if let match = Passage(text: text, category: category, metadata: metadata)?
                .selectPassage(for: length, excluding: exclusions)
            {
                return .found(match)
            }
        }
        return .exhausted
    }
}
