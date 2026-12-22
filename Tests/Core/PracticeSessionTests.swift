import Testing
@testable import TypingPractice

/// Exercises scoring with committed text snapshots, independent of the installed IME.
@MainActor
struct PracticeSessionTests {
    @Test func correctionsReplacePreviousScore() {
        let session = PracticeSession(passage: "中国人")
        #expect(session.accuracy == nil)
        session.update(committedText: "中果")
        #expect(session.accuracy == 0.5)
        session.update(committedText: "中")
        #expect(session.accuracy == 1)
        #expect(!session.isComplete)
        session.update(committedText: "中国人")
        #expect(session.correct == 3)
        #expect(session.isComplete)
    }

    @Test func multiCharacterCommitCountsOverflowAsErrors() {
        let session = PracticeSession(passage: "中国")
        session.update(committedText: "中国人民")
        #expect(session.isComplete)
        #expect(session.accuracy == 0.5)
    }

    @Test func completionFreezesUntilRetry() {
        let session = PracticeSession(passage: "你好")
        session.update(committedText: "你号")
        session.update(committedText: "你好")
        #expect(session.accuracy == 0.5)
        session.retry()
        #expect(session.passage == "你好")
        #expect(session.input.isEmpty)
        #expect(session.correct == 0)
        #expect(!session.isComplete)
    }

    @Test func comparesExtendedGraphemeClusters() {
        let session = PracticeSession(passage: "👩‍💻好")
        session.update(committedText: "👩‍💻")
        #expect(session.correct == 1)
        #expect(!session.isComplete)
    }
}
