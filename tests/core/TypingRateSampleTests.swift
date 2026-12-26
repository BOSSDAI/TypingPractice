import Testing

@testable import TypingPractice

@MainActor
struct TypingRateSampleTests {
    @Test("Each second reflects the latest committed score, including idle time and corrections")
    func sampleActiveSeconds() {
        let session = PracticeSession(passageText: "清晨阳光")
        let start = ContinuousClock.now
        session.recordKeystroke(at: start)
        session.updateCommittedText("清城", at: start + .seconds(2))
        session.updateCommittedText("清晨", at: start + .seconds(2))
        session.updateCommittedText("清", at: start + .milliseconds(3500))
        session.updateCommittedText("清晨阳关", at: start + .milliseconds(4500))

        let samples = TypingRateSample.speed(from: session.typingProgress)

        #expect(
            samples.map(\.elapsedTime) == [
                .seconds(1), .seconds(2), .seconds(3), .seconds(4), .milliseconds(4500),
            ])
        #expect(samples.map(\.value) == [0, 60, 40, 15, 40])
        #expect(
            samples.last?.value
                == session.makeStatisticsSnapshot().correctCharactersPerMinute)
    }

    @Test(
        "An attempt ending within the first second has a single final point",
        arguments: [Duration.milliseconds(500), .seconds(1)])
    func sampleShortAttempt(duration: Duration) {
        let progress = [TypingProgress(elapsedTime: duration, correctCharacterCount: 1)]

        let samples = TypingRateSample.speed(from: progress)

        #expect(samples.map(\.elapsedTime) == [duration])
    }

    @Test("Without positive elapsed time there is no speed to plot")
    func omitUndefinedSpeed() {
        let session = PracticeSession(passageText: "清晨")

        #expect(TypingRateSample.speed(from: session.typingProgress).isEmpty)

        // If no key was recorded, one edit can start and finish the exercise.
        session.updateCommittedText("清晨")

        #expect(TypingRateSample.speed(from: session.typingProgress).isEmpty)
    }

    @Test("Keystrokes count during composition and the final average includes idle time")
    func sampleKeystrokesBeforeCommit() {
        let session = PracticeSession(passageText: "清晨")
        let start = ContinuousClock.now
        session.recordKeystroke(at: start)
        session.discardPendingKeystrokes()
        session.recordKeystroke(at: start + .milliseconds(500))
        session.recordKeystroke(isBackspace: true, at: start + .seconds(1))
        session.recordKeystroke(at: start + .seconds(1))
        session.recordKeystroke(at: start + .milliseconds(1500))
        session.updateCommittedText("清晨", at: start + .milliseconds(2500))
        session.recordKeystroke(at: start + .seconds(3))

        let stats = session.makeStatisticsSnapshot()
        let samples = TypingRateSample.keystrokes(
            from: session.keystrokeTimes, through: stats.elapsedTime)

        #expect(samples.map(\.elapsedTime) == [.seconds(1), .seconds(2), .milliseconds(2500)])
        #expect(samples.map(\.value) == [4, 2.5, 2])
        #expect(samples.last?.value == stats.keystrokesPerSecond)
    }

    @Test("Keystroke samples exclude a pause and reset on retry")
    func sampleActiveKeystrokes() {
        let session = PracticeSession(passageText: "清晨")
        let start = ContinuousClock.now
        session.recordKeystroke(at: start)
        session.togglePause(at: start + .milliseconds(500))
        session.recordKeystroke(at: start + .seconds(1))
        session.togglePause(at: start + .milliseconds(5500))
        session.recordKeystroke(at: start + .seconds(6))
        session.recordKeystroke(at: start + .seconds(7))
        session.updateCommittedText("清晨", at: start + .seconds(7))

        let samples = TypingRateSample.keystrokes(
            from: session.keystrokeTimes, through: session.makeStatisticsSnapshot().elapsedTime)

        #expect(samples.map(\.elapsedTime) == [.seconds(1), .seconds(2)])
        #expect(samples.map(\.value) == [2, 1.5])

        session.restartAttempt()
        #expect(session.keystrokeTimes.isEmpty)
    }

    @Test("A short attempt has one final keystroke rate, but undefined rates have no points")
    func sampleShortKeystrokeAttempt() {
        let samples = TypingRateSample.keystrokes(from: [.zero], through: .milliseconds(500))

        #expect(samples == [TypingRateSample(elapsedTime: .milliseconds(500), value: 2)])
        #expect(TypingRateSample.keystrokes(from: [.zero], through: .zero).isEmpty)
        #expect(TypingRateSample.keystrokes(from: [], through: .seconds(2)).isEmpty)
    }
}
