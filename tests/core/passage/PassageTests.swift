import Foundation
import Testing

@testable import TypingPractice

@MainActor
struct PassageTests {
    @Test("Plain text uses the same cleanup and conversion without publication details")
    func preparePlainText() {
        let passage = Passage(text: "\n風起了。\r\n　\n  雲散了。\n")

        #expect(passage.text == "风起了。\n  云散了。")
        #expect(passage.wasConvertedToSimplifiedChinese)
        #expect(passage.category == nil)
        #expect(passage.metadata == nil)
        #expect(!passage.isExcerpt)
    }

    @Test(
        "Manual practice scores the converted quotation marks and preserves existing curly quotes",
        arguments: [
            ("他說：「她說『好』。」", "他说：“她说‘好’。”"),
            ("「好！」", "“好！”"),
            ("「甲」和『乙』", "“甲”和‘乙’"),
            ("他说：“她说‘好’。”", "他说：“她说‘好’。”"),
        ])
    func scoreQuotationMarks(source: String, expected: String) {
        let session = PracticeSession(passageText: source)

        session.updateCommittedText(expected)

        #expect(session.passage.text == expected)
        #expect(session.passage.wasConvertedToSimplifiedChinese == (source != expected))
        #expect(session.correctCharacterCount == expected.count)
        #expect(session.isCompleted)
    }

    @Test("Only the normalized body counts toward practice progress")
    func countPracticeCharacters() throws {
        let metadata = try makeMetadata()

        let passage = try #require(
            Passage(text: "\n山间，\r\n \t\n  风起。\n", category: .foreignProse, metadata: metadata))

        #expect(passage.text == "山间，\n  风起。")
        #expect(passage.characterCount == 9)
        #expect(!passage.wasConvertedToSimplifiedChinese)
        #expect(passage.category == .foreignProse)
        #expect(passage.metadata == metadata)
    }

    @Test("All categories use simplified Chinese without modifying the original edition")
    func simplifyPassageText() throws {
        let metadata = try makeMetadata(title: "風與雲")

        for category in PassageCategory.allCases {
            let passage = try #require(
                Passage(text: "風起了。\n\n  雲散了。", category: category, metadata: metadata))

            #expect(passage.text == "风起了。\n  云散了。")
            #expect(passage.wasConvertedToSimplifiedChinese)
            #expect(passage.metadata == metadata)
            #expect(passage.metadata?.title?.simplifiedChinese == "风与云")
        }
    }

    @Test("An untitled work and its excerpt share the same metadata")
    func distinguishExcerptFromFullWork() throws {
        let metadata = try makeMetadata(title: nil)

        let fullWork = try #require(
            Passage(text: "风起了。雨停了。", category: .chineseProse, metadata: metadata))
        let excerpt = try #require(
            Passage(text: "雨停了。", category: .chineseProse, metadata: metadata, isExcerpt: true))

        let original = try #require(fullWork.metadata)
        #expect(original.title == nil)
        #expect(!fullWork.isExcerpt)
        #expect(excerpt.isExcerpt)
        #expect(excerpt.metadata == fullWork.metadata)
    }

    @Test("Empty and whitespace-only passages are rejected", arguments: ["", " \t", "\n　\r\n"])
    func rejectBlankText(_ text: String) throws {
        let metadata = try makeMetadata()

        #expect(Passage(text: text, category: .quotation, metadata: metadata) == nil)
    }

    @Test("An edition without a stated license or public-domain basis is rejected")
    func rejectMissingLicense() throws {
        let metadata = try makeMetadata(license: " \n")

        #expect(Passage(text: "风起。", category: .foreignProse, metadata: metadata) == nil)
    }

    @Test("A long source remains intact for later excerpt selection")
    func preserveFullText() throws {
        let text = String(repeating: "山", count: 3_001)
        let metadata = try makeMetadata()

        let passage = try #require(
            Passage(text: text, category: .foreignFiction, metadata: metadata))

        #expect(passage.text == text)
    }

    /// Builds source details for passage validation tests.
    ///
    /// - Parameter title: The original work's title, or `nil` for an untitled work.
    /// - Parameter license: The license to check. Some tests use a blank license.
    /// - Returns: Metadata with the supplied title and license and a fixed source URL.
    private func makeMetadata(
        title: String? = "山间", license: String = "Public domain"
    ) throws -> PassageMetadata {
        let url = try #require(URL(string: "https://example.org/work"))
        return PassageMetadata(
            title: title, author: "作者", translator: "译者",
            publicationDate: DateComponents(year: 1900),
            url: url, license: license, licenseURL: nil, attribution: nil)
    }
}
