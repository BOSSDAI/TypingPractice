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
        #expect(session.makeStatisticsSnapshot().correctCharactersPerMinute == 40)
    }

    @Test("Continuous typing can commit whole phrases more than three seconds apart")
    func sampleBetweenPhraseCommits() {
        let progress = [
            TypingProgress(elapsedTime: .milliseconds(900), correctCharacterCount: 2),
            TypingProgress(elapsedTime: .milliseconds(4300), correctCharacterCount: 8),
            TypingProgress(elapsedTime: .milliseconds(7700), correctCharacterCount: 14),
            TypingProgress(elapsedTime: .milliseconds(11100), correctCharacterCount: 20),
        ]

        let samples = TypingRateSample.speed(from: progress)

        #expect(samples.first { $0.elapsedTime == .seconds(4) }?.value == 30)
        #expect(samples.first { $0.elapsedTime == .seconds(11) }?.value == 72)
        #expect(samples.last?.value == 144)
    }

    @Test("Speed and keystrokes use their own windows without changing the overall results")
    func slowerFinish() {
        let session = PracticeSession(passageText: "清晨阳光")
        let start = ContinuousClock.now
        session.recordKeystroke(at: start)
        session.recordKeystroke(at: start + .seconds(1))
        session.updateCommittedText("清晨阳", at: start + .seconds(1))
        session.recordKeystroke(at: start + .seconds(3))
        session.recordKeystroke(at: start + .seconds(6))
        session.updateCommittedText("清晨阳光", at: start + .seconds(6))

        let stats = session.makeStatisticsSnapshot()
        let speed = TypingRateSample.speed(from: session.typingProgress)
        let keys = TypingRateSample.keystrokes(
            from: session.keystrokeTimes, through: stats.elapsedTime)

        #expect(speed.map(\.value) == [180, 90, 60, 45, 36, 12])
        #expect(keys.last?.value == 1.0 / 3)
        #expect(stats.correctCharactersPerMinute == 40)
        #expect(stats.keystrokesPerSecond == 4.0 / 6)
    }

    @Test(
        "Both windows grow with active time and stop at one minute",
        arguments: [
            (60, 5, 3), (100, 5, 3), (150, 8, 5), (300, 15, 9),
            (600, 30, 18), (1_200, 60, 36), (3_600, 60, 60),
        ])
    func adaptWindows(seconds: Int, expectedSpeedWindow: Int, expectedKeyWindow: Int) {
        let duration = Duration.seconds(seconds)

        let speedWindow = TypingRateSample.calculateSpeedWindowSeconds(for: duration)
        let keyWindow = TypingRateSample.calculateKeystrokeWindowSeconds(for: duration)

        #expect(speedWindow == expectedSpeedWindow)
        #expect(keyWindow == expectedKeyWindow)
    }

    @Test("Repeated bursts settle into a steady rate on both ten-minute charts")
    func smoothRepeatedBursts() {
        // Six correct characters and twelve keys per six-second cycle.
        let progress = (1...100).map { cycle in
            TypingProgress(elapsedTime: .seconds(cycle * 6), correctCharacterCount: cycle * 6)
        }
        let times = (0..<100).flatMap { cycle in
            (1...12).map { Duration.milliseconds(cycle * 6_000 + $0 * 200) }
        }

        let speed = TypingRateSample.speed(from: progress)
        let keys = TypingRateSample.keystrokes(from: times, through: .seconds(600))
        let steadySpeed = speed.drop { $0.elapsedTime < .seconds(30) }
        let steadyKeys = keys.drop { $0.elapsedTime < .seconds(18) }

        #expect(speed.count == 600)
        #expect(keys.count == 600)
        #expect(steadySpeed.allSatisfy { $0.value == 60 })
        #expect(steadyKeys.allSatisfy { $0.value == 2 })
    }

    @Test("A pause does not lengthen either window or change the overall averages")
    func excludePauseFromWindows() {
        let session = PracticeSession(passageText: "清晨阳光")
        let start = ContinuousClock.now
        session.recordKeystroke(at: start)
        session.togglePause(at: start + .seconds(1))
        session.togglePause(at: start + .seconds(601))
        session.recordKeystroke(at: start + .seconds(890))
        session.updateCommittedText("清晨", at: start + .seconds(890))
        session.recordKeystroke(at: start + .seconds(894))
        session.updateCommittedText("清晨阳光", at: start + .milliseconds(900_500))

        let stats = session.makeStatisticsSnapshot()
        let speed = TypingRateSample.speed(from: session.typingProgress)
        let keys = TypingRateSample.keystrokes(
            from: session.keystrokeTimes, through: stats.elapsedTime)

        #expect(speed.last == TypingRateSample(elapsedTime: .milliseconds(300_500), value: 16))
        #expect(keys.last == TypingRateSample(elapsedTime: .milliseconds(300_500), value: 1.0 / 9))
        #expect(stats.correctCharactersPerMinute == 240 / 300.5)
        #expect(stats.keystrokesPerSecond == 3 / 300.5)
    }

    @Test("The fractional finish excludes the event exactly at the left boundary")
    func fractionalWindow() {
        let times: [Duration] = [
            .zero, .milliseconds(1500), .milliseconds(1501), .milliseconds(4500),
        ]
        let progress = [
            TypingProgress(elapsedTime: .milliseconds(1500), correctCharacterCount: 2),
            TypingProgress(elapsedTime: .milliseconds(1501), correctCharacterCount: 3),
            TypingProgress(elapsedTime: .milliseconds(6500), correctCharacterCount: 4),
        ]

        let speed = TypingRateSample.speed(from: progress)
        let keys = TypingRateSample.keystrokes(from: times, through: .milliseconds(4500))

        #expect(speed.last == TypingRateSample(elapsedTime: .milliseconds(6500), value: 24))
        #expect(keys.last?.value == 2.0 / 3)
        #expect(keys.last?.elapsedTime == .milliseconds(4500))
    }

    @Test("Idle windows and a net loss of correct characters plot zero")
    func zeroRates() {
        let progress = [
            TypingProgress(elapsedTime: .seconds(1), correctCharacterCount: 3),
            TypingProgress(elapsedTime: .seconds(7), correctCharacterCount: 1),
            TypingProgress(elapsedTime: .seconds(8), correctCharacterCount: 4),
        ]

        let speed = TypingRateSample.speed(from: progress)
        let keys = TypingRateSample.keystrokes(from: [.zero], through: .seconds(5))

        #expect(speed.map(\.value) == [180, 90, 60, 45, 36, 0, 0, 12])
        #expect(keys.map(\.value) == [1, 0.5, 1.0 / 3, 0, 0])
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
