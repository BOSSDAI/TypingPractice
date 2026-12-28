import Foundation
import Testing

@testable import TypingPractice

@MainActor
struct LiveWikiDiscoveryTests {
    // To run live discovery, prefix xcodebuild test with TEST_RUNNER_VERIFY_ONLINE_PASSAGES=1.
    @Test(
        "Discover live editions without supplying any work titles",
        .enabled(if: ProcessInfo.processInfo.environment["VERIFY_ONLINE_PASSAGES"] == "1"),
        .serialized,
        arguments: [
            (PassageCategory.classicalPoetry, 50),
            (.classicalProse, 500),
            (.chineseProse, 500),
            (.chineseFiction, 3_000),
            (.foreignFiction, 500),
            (.foreignProse, 500),
            (.quotation, 50),
            (.dailyConversation, 100),
            (.encyclopedia, 150),
        ])
    func discover(category: PassageCategory, upperBound: Int) async throws {
        let roots = try #require(WikiPassageCatalog.queriesByCategory[category])
        var provider = WikiPassageProvider(roots: [category: roots])
        let length = try #require(PassageLengthSelection(upperBound: upperBound))

        var result = try await provider.findPassage(
            preferredCategories: [category], length: length, excluding: [])
        if case .noMatchYet = result {
            result = try await provider.findPassage(
                preferredCategories: [category], length: length, excluding: [])
        }

        guard case .found(let passage) = result, let metadata = passage.metadata else {
            Issue.record("No \(category) match for \(length.range) in two draws")
            return
        }

        #expect(passage.category == category)
        #expect(length.range.contains(passage.characterCount))
        #expect(
            metadata.url.host
                == (category == .encyclopedia ? "zh.wikipedia.org" : "zh.wikisource.org"))
        #expect(metadata.licenseURL != nil)
        #expect(!passage.text.containsMarkup(#"\{\{|\[\[|https?://|<ref"#))

        let session = PracticeSession(passage: passage)

        session.restartAttempt()

        #expect(session.passage == passage)
    }
}
