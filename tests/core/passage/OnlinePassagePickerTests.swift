import Foundation
import Testing

@testable import TypingPractice

@MainActor
final class OnlinePassagePickerTests {
    private let suite = "OnlinePassagePickerTests.\(UUID().uuidString)"
    private let wikisourceClient = PreviewClient()

    deinit {
        UserDefaults(suiteName: suite)?.removePersistentDomain(forName: suite)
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
        let reopened = try makePicker()
        #expect(reopened.selectedCharacterLimit == 3_000)
        #expect(reopened.selectedCategories == [.classicalPoetry])
        #expect(reopened.previewPassage == nil)

        reopened.selectCategories(reopened.availableCategories)
        let reset = try makePicker()
        #expect(reset.selectedCategories == reset.availableCategories)
    }

    @Test("Clearing all categories blocks requests without erasing the last valid preference")
    func clearCategories() async throws {
        let picker = try makePicker()
        picker.selectCategories([.classicalProse])
        picker.selectCategories([])
        await picker.loadPreview()
        #expect(wikisourceClient.requests.isEmpty)
        #expect(picker.previewPassage == nil)
        let reopened = try makePicker()
        #expect(reopened.selectedCategories == [.classicalProse])
    }

    @Test("An empty result does not widen the interval and fallback keeps the preferred category")
    func fallBackWithinInterval() async throws {
        let picker = try makePicker()
        picker.selectCategories([.classicalPoetry])
        await picker.loadPreview()
        #expect(picker.previewState == .noMatchingPassage)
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
        let picker = try makePicker(currentPassageText: wikisourceClient.poem)
        picker.selectLength(50)
        await picker.loadPreview()
        let first = try #require(picker.previewPassage)
        #expect(first.characterCount == 40)
        #expect(first.isExcerpt)

        picker.requestAnotherPassage()
        await picker.loadPreview()
        let second = try #require(picker.previewPassage)
        #expect(second.characterCount == 30)
        #expect(second.metadata == first.metadata)
        picker.requestAnotherPassage()
        await picker.loadPreview()
        #expect(picker.previewState == .noMorePassages)
        #expect(picker.previewPassage == second)

        picker.selectLength(100)
        #expect(picker.previewPassage == nil)
        picker.selectLength(50)
        await picker.loadPreview()
        #expect(picker.previewPassage == first)
    }

    @Test("A failed draw keeps the last preview and retry can still find a different one")
    func retryRequest() async throws {
        let picker = try makePicker()
        picker.selectLength(50)
        picker.selectCategories([.classicalPoetry])
        await picker.loadPreview()
        let first = try #require(picker.previewPassage)
        #expect(first.text == wikisourceClient.poem)

        wikisourceClient.isOffline = true
        picker.requestAnotherPassage()
        await picker.loadPreview()
        #expect(picker.previewState == .loadFailed)
        #expect(picker.previewPassage == first)

        wikisourceClient.isOffline = false
        picker.requestAnotherPassage()
        await picker.loadPreview()
        #expect(picker.previewState == .ready)
        #expect(picker.previewPassage?.category == .classicalProse)
    }

    @Test("Changing the filters keeps an old response from replacing the preview")
    func ignoreStaleResponse() async throws {
        let picker = try makePicker()
        picker.selectLength(50)
        wikisourceClient.onFetch = { [weak picker] in picker?.selectLength(100) }
        await picker.loadPreview()
        #expect(picker.previewState == .loading)
        #expect(picker.previewPassage == nil)

        wikisourceClient.onFetch = nil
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
        let userDefaults = try #require(UserDefaults(suiteName: suite))
        let categories: [PassageCategory] = [.classicalPoetry, .classicalProse]
        let reviewedWorks = categories.enumerated().map { id, category in
            WikisourceWork(
                revisionID: id, title: "作品\(id)", author: "作者", category: category,
                body: .onlyInclude(footer: "{{公有领域}}"),
                publicDomainBasis: "公有领域", attribution: "作者")
        }
        return OnlinePassagePicker(
            currentPassageText: currentPassageText, userDefaults: userDefaults,
            wikisourceClient: wikisourceClient, reviewedWorks: reviewedWorks)
    }
}

@MainActor
private final class PreviewClient: WikisourceClient {
    let poem = "山静。\n水清。"
    var requests: [Int] = []
    var isOffline = false
    var onFetch: (() -> Void)?

    /// Lets the test change the filters before the mock client returns the page.
    ///
    /// - Parameter id: The requested test revision.
    /// - Returns: A revision with a known body and copyright notice.
    /// - Throws: A network error when offline or a test failure if the URL is invalid.
    func fetchPageRevision(id: Int) async throws -> WikisourcePageRevision {
        requests.append(id)
        onFetch?()
        if isOffline { throw URLError(.notConnectedToInternet) }
        let prose = String(repeating: "山", count: 39) + "。" + String(repeating: "水", count: 29) + "。"
        let text = id == 0 ? poem : prose
        let url = try #require(URL(string: "https://example.org/work/\(id)"))
        return WikisourcePageRevision(
            id: id, title: "作品\(id)", contentModel: "wikitext",
            source: "<onlyinclude>\(text)</onlyinclude>{{公有领域}}", permalink: url)
    }
}
