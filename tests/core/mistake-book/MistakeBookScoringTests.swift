import Testing

@testable import TypingPractice

@MainActor
struct MistakeBookScoringTests {
    @Test("Repeated occurrences have separate results and overlapping prefixes are counted once")
    func matchParagraph() {
        let index = MistakeBookIndex(terms: ["喜", "喜好", "喜好者", "好", "𠮷"])
        let session = PracticeSession(passage: Passage(builtInText: "喜好，喜好喜。𠮷"))
        session.updateCommittedText("喜好，喜号喜。𠮷")

        let score = index.score(session)

        #expect(
            score.totals == [
                "喜好": TermScore(correct: 1, errors: 1), "喜": TermScore(correct: 1),
                "𠮷": TermScore(correct: 1),
            ])
        #expect(score.occurrences == [0..<2, 3..<5, 5..<6, 7..<8])
    }

    @Test("Prior mistakes and composition edits count once despite multiple corrections")
    func scoreCorrections() {
        let index = MistakeBookIndex(terms: ["喜好", "风景"])
        let session = PracticeSession(passageText: "喜好风景")
        session.updateCommittedText("洗号")
        session.updateCommittedText("喜号")
        session.updateCommittedText("喜好")
        session.recordKeystroke(isBackspace: true, isComposing: true)
        session.updateCommittedText("喜好风景")

        let score = index.score(session)

        #expect(score.totals == ["喜好": TermScore(errors: 1), "风景": TermScore(errors: 1)])
    }

    @Test("Shuffling changes positions but scoring follows whole assigned words")
    func scoreShuffledDrill() {
        let index = MistakeBookIndex(terms: ["喜好", "好", "山", "山喜好"])
        let passage = Passage(practiceTerms: ["喜好", "山"]).shufflingCharacters()
        let session = PracticeSession(passage: passage)
        session.updateCommittedText("山喜号")

        let score = index.score(session)

        #expect(score.totals == ["山": TermScore(correct: 1), "喜好": TermScore(errors: 1)])
    }

    @Test("Single-character drills do not combine into a phrase")
    func scoreSeparateCharacters() {
        let index = MistakeBookIndex(terms: ["喜好", "好"])
        let session = PracticeSession(passage: Passage(practiceTerms: ["喜", "好"]))
        session.updateCommittedText("喜好")

        let score = index.score(session)

        #expect(score.totals == ["好": TermScore(correct: 1)])
    }

    @Test("Incomplete exercises cannot affect the book")
    func ignorePartialInput() {
        let index = MistakeBookIndex(terms: ["喜好"])
        let session = PracticeSession(passageText: "喜好。")
        session.updateCommittedText("喜好")

        let score = index.score(session)

        #expect(score.totals.isEmpty)
    }
}
