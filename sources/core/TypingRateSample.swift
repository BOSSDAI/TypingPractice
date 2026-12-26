/// One point on a running average curve, excluding paused time.
struct TypingRateSample: Equatable {
    let elapsedTime: Duration
    let value: Double

    static func speed(from progress: [TypingProgress]) -> [TypingRateSample] {
        guard let finish = progress.last else { return [] }
        return makeSamples(
            from: progress.lazy.map { ($0.elapsedTime, $0.correctCharacterCount) },
            through: finish.elapsedTime, calculateRate: PracticeStatistics.calculateSpeed)
    }

    /// The IME may commit the final text well after the last key was pressed.
    static func keystrokes(from times: [Duration], through finishTime: Duration)
        -> [TypingRateSample]
    {
        guard !times.isEmpty else { return [] }
        return makeSamples(
            from: times.enumerated().lazy.map { ($0.element, $0.offset + 1) },
            through: finishTime, calculateRate: PracticeStatistics.calculateKeystrokeRate)
    }

    /// Include every event on a whole second before sampling it, and the exact finish once.
    private static func makeSamples(
        from events: some Sequence<(Duration, Int)>, through finishTime: Duration,
        calculateRate: (Int, Duration) -> Double?
    ) -> [TypingRateSample] {
        var samples: [TypingRateSample] = []
        var events = events.makeIterator()
        var next = events.next()
        var count = 0
        var elapsedTime = Duration.zero
        while elapsedTime < finishTime {
            elapsedTime = min(elapsedTime + .seconds(1), finishTime)
            while let (time, newCount) = next, time <= elapsedTime {
                count = newCount
                next = events.next()
            }
            if let value = calculateRate(count, elapsedTime) {
                samples.append(TypingRateSample(elapsedTime: elapsedTime, value: value))
            }
        }
        return samples
    }
}
