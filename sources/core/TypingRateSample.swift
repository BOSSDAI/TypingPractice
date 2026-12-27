/// One point on the trailing average curve, excluding paused time.
struct TypingRateSample: Equatable {
    let elapsedTime: Duration
    let value: Double

    /// Returns the speed chart's trailing window in whole seconds of active practice.
    /// Allow at least five seconds for the IME to commit a phrase.
    static func calculateSpeedWindowSeconds(for activeTime: Duration) -> Int {
        calculateWindowSeconds(for: activeTime, fraction: 0.05, minimum: 5)
    }

    /// Returns the keystroke chart's trailing window in whole seconds of active practice.
    static func calculateKeystrokeWindowSeconds(for activeTime: Duration) -> Int {
        calculateWindowSeconds(for: activeTime, fraction: 0.03, minimum: 3)
    }

    /// Limit smoothing to one minute so sustained changes still show on very long attempts.
    private static func calculateWindowSeconds(
        for activeTime: Duration, fraction: Double, minimum: Int
    ) -> Int {
        let seconds = activeTime / .seconds(1)
        return min(60, max(minimum, Int((seconds * fraction).rounded())))
    }

    /// Samples net correct characters per minute at each second and at the final edit.
    static func speed(from progress: [TypingProgress]) -> [TypingRateSample] {
        guard let finish = progress.last else {
            return []
        }
        return makeSamples(
            from: progress.lazy.map { ($0.elapsedTime, $0.correctCharacterCount) },
            through: finish.elapsedTime,
            windowSeconds: calculateSpeedWindowSeconds(for: finish.elapsedTime),
            calculateRate: PracticeStatistics.calculateSpeed)
    }

    /// Samples keystrokes per second through the final commit, which can follow the last key.
    static func keystrokes(from times: [Duration], through finishTime: Duration)
        -> [TypingRateSample]
    {
        guard !times.isEmpty else {
            return []
        }
        return makeSamples(
            from: times.indices.lazy.map { (times[$0], $0 + 1) },
            through: finishTime,
            windowSeconds: calculateKeystrokeWindowSeconds(for: finishTime),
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
