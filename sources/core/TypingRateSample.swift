/// One point on the trailing average curve, excluding paused time.
struct TypingRateSample: Equatable {
    // The IME can commit several characters at once, seconds after the first keystroke.
    static let speedWindowSeconds = 5
    static let keystrokeWindowSeconds = 3

    let elapsedTime: Duration
    let value: Double

    static func speed(from progress: [TypingProgress]) -> [TypingRateSample] {
        guard let finish = progress.last else { return [] }
        return makeSamples(
            from: progress.lazy.map { ($0.elapsedTime, $0.correctCharacterCount) },
            through: finish.elapsedTime, windowSeconds: speedWindowSeconds,
            calculateRate: PracticeStatistics.calculateSpeed)
    }

    /// The IME may commit the final text well after the last key was pressed.
    static func keystrokes(from times: [Duration], through finishTime: Duration)
        -> [TypingRateSample]
    {
        guard !times.isEmpty else { return [] }
        return makeSamples(
            from: times.indices.lazy.map { (times[$0], $0 + 1) },
            through: finishTime, windowSeconds: keystrokeWindowSeconds,
            calculateRate: PracticeStatistics.calculateKeystrokeRate)
    }

    /// Each cursor advances once through the cumulative counts, including at a fractional finish.
    private static func makeSamples(
        from events: some Collection<(Duration, Int)>, through finishTime: Duration,
        windowSeconds: Int, calculateRate: (Int, Duration) -> Double?
    ) -> [TypingRateSample] {
        let window = Duration.seconds(windowSeconds)
        var samples: [TypingRateSample] = []
        var leading = events[...]
        var trailing = events[...]
        var endCount = 0
        var startCount = 0
        var elapsedTime = Duration.zero
        while elapsedTime < finishTime {
            elapsedTime = min(elapsedTime + .seconds(1), finishTime)
            while let (time, count) = leading.first, time <= elapsedTime {
                endCount = count
                leading.removeFirst()
            }
            // Include the first key at time zero until the first full window has passed.
            if elapsedTime > window {
                while let (time, count) = trailing.first, time <= elapsedTime - window {
                    startCount = count
                    trailing.removeFirst()
                }
            }

            // Deleting earlier correct text can reduce the score. Show zero for no net progress.
            let gain = max(0, endCount - startCount)
            let value = calculateRate(gain, min(elapsedTime, window)) ?? 0
            samples.append(TypingRateSample(elapsedTime: elapsedTime, value: value))
        }
        return samples
    }
}
