import Foundation
import Testing

@testable import TypingPractice

@MainActor
struct PassageShuffleTests {
    @Test(
        "Shuffling preserves characters, punctuation and whitespace positions",
        arguments: ["甲乙", "甲甲甲乙", "你好，世界！", "甲 乙\n丙　丁", "👩🏽‍💻🌧️好好学习"])
    func shuffleCharacters(_ text: String) {
        let original = Passage(text: text)

        let shuffled = original.shufflingCharacters()

        #expect(original.canShuffle)
        #expect(shuffled.isShuffled)
        #expect(shuffled.text != original.text)
        #expect(shuffled.text.sorted() == original.text.sorted())
        #expect(whitespacePositions(in: shuffled.text) == whitespacePositions(in: original.text))
        #expect(shuffled.restoringOriginalOrder() == original)
    }

    @Test(
        "A passage without two distinct movable characters stays unchanged",
        arguments: ["", "字", "哈 哈\n哈", "同同同"])
    func keepOnlyPossibleOrder(_ text: String) {
        let passage = Passage(text: text)

        let shuffled = passage.shufflingCharacters()

        #expect(!passage.canShuffle)
        #expect(shuffled == passage)
    }

    @Test(
        "Repeated shuffles keep the loaded character set and restart keeps the preview order",
        arguments: CommonCharacterExercise.allCases)
    func restartShuffledExercise(_ exercise: CommonCharacterExercise) throws {
        let original = try #require(exercise.loadPassage())
        let first = original.shufflingCharacters()
        let preview = first.shufflingCharacters()
        let session = PracticeSession(passage: preview)

        session.updateCommittedText(preview.text)
        let score = session.correctCharacterCount
        session.restartAttempt()

        #expect(preview.text != first.text)
        #expect(preview.text.sorted() == original.text.sorted())
        #expect(preview.restoringOriginalOrder() == original)
        #expect(score == original.characterCount)
        #expect(session.passage == preview)
        #expect(session.committedText.isEmpty)
    }

    @Test("Shuffling retains the online source, conversion flag and duplicate detection")
    func preserveOnlineSource() throws {
        let url = try #require(URL(string: "https://example.org/work"))
        let metadata = PassageMetadata(
            title: "山水", author: "作者", translator: nil, publicationDate: nil,
            url: url, license: "Public domain", licenseURL: nil, attribution: nil)
        let source = try #require(
            Passage(text: "風起雲湧", category: .chineseProse, metadata: metadata, isExcerpt: true))

        let shuffled = source.shufflingCharacters()

        #expect(shuffled.originalText == "风起云涌")
        #expect(shuffled.wasConvertedToSimplifiedChinese)
        #expect(shuffled.metadata == metadata)
        #expect(shuffled.category == source.category)
        #expect(shuffled.isExcerpt)
        #expect(shuffled.fingerprint == source.fingerprint)
        #expect(shuffled.restoringOriginalOrder() == source)
    }

    @Test("Shuffling a practice set and restarting preserve complete terms and exact forms")
    func practiceSelectedTerms() {
        let passage = Passage(practiceTerms: ["喜好", "風景", "喜好", "風景"])
        let session = PracticeSession(passage: passage.shufflingCharacters())

        session.restartAttempt()

        #expect(session.passage.text != passage.text)
        #expect(session.passage.text.replacing("喜好", with: "").replacing("風景", with: "").isEmpty)
        #expect(session.passage.restoringOriginalOrder() == passage)
        #expect(!Passage(practiceTerms: ["喜好", "喜好"]).canShuffle)
    }

    @Test("A different grouping counts as a shuffle even when the characters are identical")
    func shuffleTermBoundaries() {
        let original = Passage(practiceTerms: ["人", "人人"])

        let shuffled = original.shufflingCharacters()

        #expect(shuffled.text == original.text)
        #expect(shuffled.isShuffled)
        #expect(shuffled.practiceTerms == ["人人", "人"])
        #expect(shuffled.shufflingCharacters() == original)
        #expect(shuffled.restoringOriginalOrder() == original)
    }

    @Test("A single phrase cannot be split by shuffling")
    func keepSinglePhraseIntact() {
        let passage = Passage(practiceTerms: ["喜好"])

        let shuffled = passage.shufflingCharacters()

        #expect(!passage.canShuffle)
        #expect(shuffled == passage)
    }

    @Test("Single characters and ordinary text use character shuffling without term marks")
    func shuffleWithoutTerms() {
        let drill = Passage(practiceTerms: ["風", "景"])
        let article = Passage(text: "风景")

        let shuffled = drill.shufflingCharacters()

        #expect(article.practiceTerms == nil)
        #expect(drill.practiceTerms == nil)
        #expect(shuffled.practiceTerms == nil)
        #expect(shuffled.text == "景風")
    }

    private func whitespacePositions(in text: String) -> [Int] {
        text.enumerated().compactMap { $0.element.isWhitespace ? $0.offset : nil }
    }
}
