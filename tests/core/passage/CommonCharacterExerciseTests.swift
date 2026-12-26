import Testing

@testable import TypingPractice

@MainActor
struct CommonCharacterExerciseTests {
    @Test(
        "Each exercise uses its original boundaries without headings or line breaks",
        arguments: [
            (CommonCharacterExercise.first500, 500, "的一是了不", "七支费父统"),
            (.middle500, 500, "府查般斯倒", "浪轮默毫冰"),
            (.last500, 500, "珠鼓阶孔徐", "覆汤寿跨羊"),
            (.first1500, 1_500, "的一是了不", "覆汤寿跨羊"),
        ])
    func loadCharacterRange(
        exercise: CommonCharacterExercise, count: Int, start: String, end: String
    ) throws {
        let passage = try #require(exercise.loadPassage())

        #expect(passage.characterCount == count)
        #expect(passage.text.hasPrefix(start))
        #expect(passage.text.hasSuffix(end))
        #expect(!passage.text.contains { $0.isWhitespace })
    }

    @Test("A full practice session preserves all 1,500 distinct characters in group order")
    func practiceCompleteList() throws {
        let first = try #require(CommonCharacterExercise.first500.loadPassage())
        let middle = try #require(CommonCharacterExercise.middle500.loadPassage())
        let last = try #require(CommonCharacterExercise.last500.loadPassage())
        let complete = try #require(CommonCharacterExercise.first1500.loadPassage())
        let session = PracticeSession(passage: complete)

        session.updateCommittedText(first.text + middle.text + last.text)

        #expect(Set(complete.text).count == 1_500)
        #expect(middle.text.contains("著"))
        #expect(last.text.contains("俱"))
        #expect(session.correctCharacterCount == 1_500)
        #expect(session.isCompleted)
    }
}
