/// One point on the running average speed graph.
struct TypingSpeedSample: Equatable {
    let elapsedTime: Duration
    let correctCharactersPerMinute: Double

    /// Calculate the speed at each whole second and at the exact finish time.
    static func makeSamples(from progress: [TypingProgress]) -> [TypingSpeedSample] {
        guard let finish = progress.last else {
            return []
        }

        var samples: [TypingSpeedSample] = []
        var nextSecond: Duration = .seconds(1)
        var correctCount = 0

        func appendSample(at elapsedTime: Duration) {
            if let speed = PracticeStatistics.calculateSpeed(
                correctCharacterCount: correctCount, elapsedTime: elapsedTime)
            {
                samples.append(
                    TypingSpeedSample(elapsedTime: elapsedTime, correctCharactersPerMinute: speed))
            }
        }

        for edit in progress {
            // Include all edits made at this exact second before calculating its speed.
            while nextSecond < edit.elapsedTime {
                appendSample(at: nextSecond)
                nextSecond += .seconds(1)
            }
            correctCount = edit.correctCharacterCount
        }
        appendSample(at: finish.elapsedTime)
        return samples
    }
}
