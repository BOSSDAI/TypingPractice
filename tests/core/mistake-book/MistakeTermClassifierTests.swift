import Testing

@testable import TypingPractice

@MainActor
struct MistakeTermClassifierTests {
    @Test("The last commit decides whether 好 belongs to 喜好", arguments: [true, false])
    func correctByRetyping(retypePhrase: Bool) {
        let session = PracticeSession(passageText: "喜好。")
        session.updateCommittedText("喜号")
        session.updateCommittedText(retypePhrase ? "" : "喜")

        session.updateCommittedText("喜好")
        session.updateCommittedText("喜好。")

        let expected =
            retypePhrase
            ? MistakeTerm(text: "喜好", range: 0..<2, mistakePositions: [1])
            : MistakeTerm(text: "好", range: 1..<2, mistakePositions: [1])
        #expect(session.mistakeTerms == [expected])
        #expect(session.mistakeTerms.first?.isPhrase == retypePhrase)
        #expect(session.correctCharacterCount == 3)
    }

    @Test(
        "Selecting the entire phrase includes the unchanged first or last character",
        arguments: [("喜号", 1), ("洗好", 0)])
    func replacePhrase(input: String, position: Int) {
        let session = PracticeSession(passageText: "喜好。")
        session.updateCommittedText(input)

        session.replaceCommittedSuffix(removing: 2, with: "喜好")

        #expect(
            session.mistakeTerms == [
                MistakeTerm(text: "喜好", range: 0..<2, mistakePositions: [position])
            ])
    }

    @Test("A later confirmed phrase can regroup two identical single-character inputs")
    func recommitIdenticalText() {
        let session = PracticeSession(passageText: "喜好。")
        session.updateCommittedText("喜号")
        session.updateCommittedText("喜好")
        #expect(session.mistakeTerms.map(\.text) == ["好"])

        session.replaceCommittedSuffix(removing: 2, with: "喜好")

        #expect(session.mistakeTerms.map(\.text) == ["喜好"])
        #expect(session.typingProgress.count == 2)
    }

    @Test("Multiple corrections of one position count once in the final three-character commit")
    func correctRepeatedly() {
        let session = PracticeSession(passageText: "爱好者。")
        session.updateCommittedText("爱号")
        session.updateCommittedText("爱")
        session.updateCommittedText("爱浩")
        session.updateCommittedText("")

        session.updateCommittedText("爱好者")

        #expect(
            session.mistakeTerms == [
                MistakeTerm(text: "爱好者", range: 0..<3, mistakePositions: [1])
            ])
    }

    @Test(
        "Uncorrected errors use the original phrase and never include overflow",
        arguments: ["洗号", "洗号多余"])
    func retainPassageSpelling(input: String) {
        let session = PracticeSession(passageText: "喜好")

        session.updateCommittedText(input)

        #expect(session.isCompleted)
        #expect(
            session.mistakeTerms == [
                MistakeTerm(text: "喜好", range: 0..<2, mistakePositions: [0, 1])
            ])
    }

    @Test("Two adjacent wrong characters committed separately remain separate")
    func keepAdjacentCommitsSeparate() {
        let session = PracticeSession(passageText: "喜好")

        session.updateCommittedText("洗")
        session.updateCommittedText("洗号")

        #expect(
            session.mistakeTerms == [
                MistakeTerm(text: "喜", range: 0..<1, mistakePositions: [0]),
                MistakeTerm(text: "好", range: 1..<2, mistakePositions: [1]),
            ])
    }

    @Test("Repeated terms preserve their own locations and errors")
    func preserveOccurrences() {
        let session = PracticeSession(passageText: "喜好喜好")

        session.updateCommittedText("喜号")
        session.updateCommittedText("喜号洗好")

        #expect(
            session.mistakeTerms == [
                MistakeTerm(text: "喜好", range: 0..<2, mistakePositions: [1]),
                MistakeTerm(text: "喜好", range: 2..<4, mistakePositions: [2]),
            ])
    }

    @Test(
        "Punctuation and whitespace separate terms and can be mistakes themselves",
        arguments: ["，", "。", "！", ",", " ", "　", "\n", "\t"])
    func splitAtSeparators(separator: String) {
        let session = PracticeSession(passage: Passage(builtInText: "喜好" + separator + "清晨"))

        session.updateCommittedText("喜号X清城")

        #expect(
            session.mistakeTerms == [
                MistakeTerm(text: "喜好", range: 0..<2, mistakePositions: [1]),
                MistakeTerm(text: separator, range: 2..<3, mistakePositions: [2]),
                MistakeTerm(text: "清晨", range: 3..<5, mistakePositions: [4]),
            ])
    }

    @Test("Backspace during composition and a previous error do not duplicate a phrase")
    func includeCompositionEdits() {
        let session = PracticeSession(passageText: "喜好。")
        session.updateCommittedText("洗")
        session.updateCommittedText("")
        session.recordKeystroke(isBackspace: true, isComposing: true)

        session.updateCommittedText("喜好。")

        #expect(
            session.mistakeTerms == [
                MistakeTerm(text: "喜好", range: 0..<2, mistakePositions: [0, 1]),
                MistakeTerm(text: "。", range: 2..<3, mistakePositions: [2]),
            ])
    }

    @Test("An edited composition is regrouped if the word is later typed character by character")
    func retypeAfterCompositionEdit() {
        let session = PracticeSession(passageText: "喜好。")
        session.recordKeystroke(isBackspace: true, isComposing: true)
        session.updateCommittedText("喜好")
        #expect(session.mistakeTerms.map(\.text) == ["喜好"])

        session.updateCommittedText("")
        session.updateCommittedText("喜")
        session.updateCommittedText("喜好")

        #expect(session.mistakeTerms.map(\.text) == ["喜", "好"])
        #expect(session.positionsEverIncorrect.isEmpty)
    }

    @Test("Unchanged snapshots and cursor moves keep separate commits intact")
    func preserveCommitBoundaries() {
        let session = PracticeSession(passageText: "喜好。")
        session.updateCommittedText("洗")
        session.updateCommittedText("洗号")

        session.movePassageCursor(to: 0)
        session.updateCommittedText("洗号")

        #expect(session.mistakeTerms.map(\.text) == ["喜", "好"])
    }

    @Test("Only the tail of a long passage needs correction")
    func correctLastPhrase() {
        let prefix = String(repeating: "甲", count: 2_998)
        let session = PracticeSession(passage: Passage(builtInText: prefix + "喜好"))
        session.updateCommittedText(prefix)
        session.replaceCommittedSuffix(removing: 0, with: "洗")

        session.replaceCommittedSuffix(removing: 1, with: "喜好")

        #expect(
            session.mistakeTerms == [
                MistakeTerm(text: "喜好", range: 2_998..<3_000, mistakePositions: [2_998])
            ])
    }

    @Test("A cancelled composition and a correct commit produce no mistakes")
    func discardComposition() {
        let session = PracticeSession(passageText: "喜好")
        session.recordKeystroke(isBackspace: true, isComposing: true)
        session.discardPendingKeystrokes()

        session.updateCommittedText("喜好")

        #expect(session.mistakeTerms.isEmpty)
    }

    @Test("Deleted positions stay hidden until retyped and do not survive a retry")
    func resetAttempt() {
        let session = PracticeSession(passageText: "喜好。")
        session.updateCommittedText("喜号")
        session.updateCommittedText("喜")
        #expect(session.mistakeTerms.isEmpty)
        session.updateCommittedText("喜好")
        #expect(session.mistakeTerms.map(\.text) == ["好"])

        session.restartAttempt()
        session.updateCommittedText("喜好。")

        #expect(session.mistakeTerms.isEmpty)
    }

    @Test("Paused and completed attempts ignore edits to commit boundaries")
    func ignoreInactiveEdits() {
        let session = PracticeSession(passageText: "喜好。")
        session.updateCommittedText("喜号")
        session.togglePause()
        session.replaceCommittedSuffix(removing: 1, with: "好")
        #expect(session.mistakeTerms.map(\.text) == ["喜好"])

        session.togglePause()
        session.updateCommittedText("喜号。")
        session.replaceCommittedSuffix(removing: 2, with: "好。")

        #expect(session.mistakeTerms.map(\.text) == ["喜好"])
    }

    @Test("Editing the middle of a phrase splits the surviving parts")
    func replaceMiddleCharacter() {
        let session = PracticeSession(passageText: "甲乙丙丁戊。")
        session.updateCommittedText("一二三四五")

        session.updateCommittedText("一二丙四五")

        #expect(
            session.mistakeTerms == [
                MistakeTerm(text: "甲乙", range: 0..<2, mistakePositions: [0, 1]),
                MistakeTerm(text: "丙", range: 2..<3, mistakePositions: [2]),
                MistakeTerm(text: "丁戊", range: 3..<5, mistakePositions: [3, 4]),
            ])
    }

    @Test("An insertion moves the old suffix without absorbing it into the new commit")
    func insertBeforePhrase() {
        let session = PracticeSession(passageText: "我有喜好。")
        session.updateCommittedText("我")
        session.updateCommittedText("我喜好")

        session.updateCommittedText("我有喜好")

        #expect(
            session.mistakeTerms == [
                MistakeTerm(text: "有", range: 1..<2, mistakePositions: [1]),
                MistakeTerm(text: "喜好", range: 2..<4, mistakePositions: [2]),
            ])
    }

    @Test("Deleting repeated characters respects the selected position")
    func deleteRepeatedCharacter() {
        let session = PracticeSession(passageText: "甲乙丙丁戊")
        session.updateCommittedText("哈")
        session.updateCommittedText("哈哈哈")
        session.updateCommittedText("哈哈哈哈")

        session.replaceCommittedSuffix(removing: 4, with: "哈哈哈", unchangedTrailingCount: 3)

        #expect(session.mistakeTerms.map(\.text) == ["甲乙", "丙"])
    }

    @Test(
        "A combining scalar changes one character without moving the following phrase",
        arguments: [("e", "\u{301}", "é"), ("👩", "\u{200D}💻", "👩‍💻")])
    func extendCharacter(base: String, modifier: String, expected: String) {
        let session = PracticeSession(passage: Passage(builtInText: "我" + expected + "喜好"))
        session.updateCommittedText("我" + base)

        session.replaceCommittedSuffix(removing: 0, with: modifier)
        session.replaceCommittedSuffix(removing: 0, with: "喜号")

        #expect(
            session.mistakeTerms == [
                MistakeTerm(text: expected, range: 1..<2, mistakePositions: [1]),
                MistakeTerm(text: "喜好", range: 2..<4, mistakePositions: [3]),
            ])
    }
}
