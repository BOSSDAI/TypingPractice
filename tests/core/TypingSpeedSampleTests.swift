import Testing

@testable import TypingPractice

@MainActor
struct TypingSpeedSampleTests {
    @Test("Each second reflects the latest committed score, including idle time and corrections")
    func sampleActiveSeconds() {
        let session = PracticeSession(referenceText: "清晨阳光")
        let start = ContinuousClock.now
        session.recordKeystroke(at: start)
        session.updateCommittedText("清城", at: start + .seconds(2))
        session.updateCommittedText("清晨", at: start + .seconds(2))
        session.updateCommittedText("清", at: start + .milliseconds(3500))
        session.updateCommittedText("清晨阳关", at: start + .milliseconds(4500))

        let samples = TypingSpeedSample.makeSamples(from: session.typingProgress)

        #expect(
            samples.map(\.elapsedTime) == [
                .seconds(1), .seconds(2), .seconds(3), .seconds(4), .milliseconds(4500),
            ])
        #expect(samples.map(\.correctCharactersPerMinute) == [0, 60, 40, 15, 40])
        #expect(
            samples.last?.correctCharactersPerMinute
                == session.makeStatisticsSnapshot().correctCharactersPerMinute)
    }

    @Test(
        "An attempt ending within the first second has a single final point",
        arguments: [Duration.milliseconds(500), .seconds(1)])
    func sampleShortAttempt(duration: Duration) {
        let progress = [TypingProgress(elapsedTime: duration, correctCharacterCount: 1)]

        let samples = TypingSpeedSample.makeSamples(from: progress)

        #expect(samples.map(\.elapsedTime) == [duration])
    }

    @Test("Without positive elapsed time there is no speed to plot")
    func omitUndefinedSpeed() {
        let session = PracticeSession(referenceText: "清晨")
        #expect(TypingSpeedSample.makeSamples(from: session.typingProgress).isEmpty)

        // Without a captured key, a single commit can start and finish the attempt at once.
        session.updateCommittedText("清晨")

        #expect(TypingSpeedSample.makeSamples(from: session.typingProgress).isEmpty)
    }
}
