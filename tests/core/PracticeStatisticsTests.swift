import Testing

@testable import TypingPractice

@MainActor
struct PracticeStatisticsTests {
    @Test("An empty attempt has zero errors and no rates")
    func omitEmptyRates() {
        let statistics = PracticeStatistics(
            elapsedTime: .zero, totalKeystrokeCount: 0, effectiveKeystrokeCount: 0,
            backspaceCount: 0, committedCharacterCount: 0, correctCharacterCount: 0
        )

        let errorCount = statistics.errorCount
        let errorRate = statistics.errorRate
        let keystrokeEfficiency = statistics.keystrokeEfficiency
        let correctCharactersPerMinute = statistics.correctCharactersPerMinute
        let keystrokesPerSecond = statistics.keystrokesPerSecond
        let keystrokesPerCharacter = statistics.keystrokesPerCharacter

        #expect(errorCount == 0)
        #expect(errorRate == nil)
        #expect(keystrokeEfficiency == nil)
        #expect(correctCharactersPerMinute == nil)
        #expect(keystrokesPerSecond == nil)
        #expect(keystrokesPerCharacter == nil)
    }

    @Test("Before the first commit, keys affect typing rates but code length is undefined")
    func measurePendingComposition() {
        let statistics = PracticeStatistics(
            elapsedTime: .milliseconds(500), totalKeystrokeCount: 2, effectiveKeystrokeCount: 0,
            backspaceCount: 0, committedCharacterCount: 0, correctCharacterCount: 0
        )

        let keystrokesPerSecond = statistics.keystrokesPerSecond
        let correctCharactersPerMinute = statistics.correctCharactersPerMinute
        let keystrokeEfficiency = statistics.keystrokeEfficiency
        let keystrokesPerCharacter = statistics.keystrokesPerCharacter
        let errorRate = statistics.errorRate

        #expect(keystrokesPerSecond == 4)
        #expect(correctCharactersPerMinute == 0)
        #expect(keystrokeEfficiency == 0)
        #expect(keystrokesPerCharacter == nil)
        #expect(errorRate == nil)
    }

    @Test("Speed uses correct characters while code length includes all keystrokes")
    func calculateTypingRates() {
        let statistics = PracticeStatistics(
            elapsedTime: .milliseconds(1500), totalKeystrokeCount: 12, effectiveKeystrokeCount: 9,
            backspaceCount: 1, committedCharacterCount: 4, correctCharacterCount: 3
        )

        let errorCount = statistics.errorCount
        let errorRate = statistics.errorRate
        let correctCharactersPerMinute = statistics.correctCharactersPerMinute
        let keystrokesPerSecond = statistics.keystrokesPerSecond
        let keystrokesPerCharacter = statistics.keystrokesPerCharacter
        let keystrokeEfficiency = statistics.keystrokeEfficiency

        #expect(errorCount == 1)
        #expect(errorRate == 0.25)
        #expect(correctCharactersPerMinute == 120)
        #expect(keystrokesPerSecond == 8)
        #expect(keystrokesPerCharacter == 3)
        #expect(keystrokeEfficiency == 0.75)
    }
}
