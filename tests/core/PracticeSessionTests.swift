import Testing

@testable import TypingPractice

/// Exercises scoring with committed text snapshots, independent of the installed IME.
@MainActor
struct PracticeSessionTests {
    @Test func joinsPassageLinesWithoutAddingSpaces() {
        let session = PracticeSession(passage: "清晨，\r\n阳光\n\n穿过\r树叶。\u{2028}Hello world")
        #expect(session.passage == "清晨，阳光穿过树叶。Hello world")
    }

    @Test func pausesExcludeTimeAndIgnoreInput() {
        let session = PracticeSession(passage: "你好")
        let start = ContinuousClock.now
        session.togglePause(at: start)
        #expect(!session.isPaused)
        session.recordKey(at: start)
        session.update(committedText: "你", at: start)
        session.togglePause(at: start + .seconds(2))
        session.recordKey(at: start + .seconds(3))
        session.update(committedText: "你好", at: start + .seconds(3))
        #expect(session.input == "你")
        #expect(session.statistics(at: start + .seconds(5)).elapsed == .seconds(2))
        session.togglePause(at: start + .seconds(10))
        session.update(committedText: "你好", at: start + .seconds(11))
        #expect(session.statistics().elapsed == .seconds(3))
        #expect(session.statistics().keys == 1)
        session.togglePause()
        #expect(!session.isPaused)
        session.retry()
        session.recordKey()
        session.togglePause()
        session.retry()
        #expect(!session.isPaused)
        #expect(session.statistics().elapsed == .zero)
    }

    @Test func correctedPositionsSurviveDeletionUntilRetry() {
        let session = PracticeSession(passage: "清晨，阳光")
        session.update(committedText: "清城")
        session.update(committedText: "清")
        session.update(committedText: "清晨，")
        #expect(session.mistakePositions == [1])
        #expect(session.accuracy == 1)
        session.update(committedText: "清晨，洋")
        session.update(committedText: "清晨，阳光")
        #expect(session.mistakePositions == [1, 3])
        #expect(session.correct == 5)
        session.retry()
        #expect(session.mistakePositions.isEmpty)
    }

    @Test func effectiveKeysCreditOnlyCorrectCommits() {
        let session = PracticeSession(passage: "中国人")
        for _ in 0..<4 { session.recordKey() }
        session.update(committedText: "中果")
        #expect(session.statistics().effectiveKeys == 0)
        session.recordKey(isBackspace: true)
        session.update(committedText: "中")
        for _ in 0..<3 { session.recordKey() }
        session.update(committedText: "中国人")
        session.recordKey(isBackspace: true)
        let stats = session.statistics()
        #expect(stats.keys == 8)
        #expect(stats.effectiveKeys == 3)
        #expect(stats.keyEfficiency == 0.375)
        #expect(stats.backspaces == 1)
        session.retry()
        #expect(session.statistics().backspaces == 0)
        #expect(session.statistics().keyEfficiency == nil)
        #expect(session.statistics().effectiveKeys == 0)
    }

    @Test func discardedCompositionKeysOnlyCountTowardTotal() {
        let session = PracticeSession(passage: "你好")
        session.recordKey()
        session.cancelComposition()
        session.recordKey()
        session.recordKey()
        session.recordKey(isBackspace: true)
        session.recordKey()
        session.update(committedText: "你好")
        let stats = session.statistics()
        #expect(stats.keys == 5)
        #expect(stats.backspaces == 1)
        #expect(stats.effectiveKeys == 2)
    }

    @Test func timingIncludesCompositionAndFreezesAtCompletion() {
        let session = PracticeSession(passage: "中国")
        let start = ContinuousClock.now
        session.recordKey(at: start)
        session.recordKey(at: start + .milliseconds(250))
        #expect(session.isRunning)
        #expect(session.statistics(at: start).speed == nil)
        #expect(session.statistics(at: start).codeLength == nil)
        session.update(committedText: "中果", at: start + .seconds(2))
        session.recordKey(at: start + .seconds(3))
        let result = session.statistics(at: start + .seconds(20))
        #expect(!session.isRunning)
        #expect(result.elapsed == .seconds(2))
        #expect(result.speed == 30)
        #expect(result.keysPerSecond == 1)
        #expect(result.codeLength == 1)
        #expect(result.errorRate == 0.5)
        session.retry()
        let reset = session.statistics()
        #expect(reset.elapsed == .zero)
        #expect(reset.keys == 0)
        #expect(reset.errorRate == nil)
    }

    @Test func correctionsKeepKeystrokesAndMilliseconds() {
        let session = PracticeSession(passage: "你好")
        let start = ContinuousClock.now
        session.recordKey(at: start)
        session.update(committedText: "你", at: start)
        session.recordKey(at: start + .milliseconds(100))
        session.update(committedText: "", at: start + .milliseconds(100))
        session.recordKey(at: start + .milliseconds(200))
        session.update(committedText: "你好", at: start + .milliseconds(1234))
        let stats = session.statistics()
        #expect(stats.elapsed == .milliseconds(1234))
        #expect(stats.codeLength == 1.5)
        #expect(stats.errors == 0)
    }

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
        #expect(session.cursor == 1)
        #expect(!session.isComplete)
    }

    @Test func referenceFeedbackTracksCorrectionsAndRetry() {
        let session = PracticeSession(passage: "清晨，阳光")
        session.update(committedText: "清城，")
        #expect(session.matches == [true, false, true])
        #expect(session.cursor == 3)
        session.moveCursor(to: 1)
        #expect(session.cursor == 1)
        #expect(session.correct == 2)
        session.update(committedText: "清晨")
        #expect(session.matches == [true, true])
        #expect(session.cursor == 2)
        session.update(committedText: "清晨，阳光")
        session.moveCursor(to: 0)
        #expect(session.cursor == session.passage.count)
        session.retry()
        #expect(session.matches.isEmpty)
        #expect(session.cursor == 0)
    }
}
