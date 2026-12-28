/// Statistics for one attempt. A rate is `nil` until there is enough data to calculate it.
struct PracticeStatistics {
    // MARK: - Stored Properties

    /// 用时
    ///
    /// Active practice time, excluding pauses.
    let elapsedTime: Duration

    /// 总击键
    ///
    /// Includes backspaces and keys typed before the user canceled IME input.
    let totalKeystrokeCount: Int

    /// 有效击键
    ///
    /// Keys used to type correct text. Keys erased before confirming IME input do not count.
    let effectiveKeystrokeCount: Int

    /// 退格数
    let backspaceCount: Int

    /// 已打字数
    let committedCharacterCount: Int

    /// 正确字数
    let correctCharacterCount: Int

    // MARK: - Computed Properties

    /// 击键有效率
    ///
    /// Effective keystrokes divided by all keystrokes, including backspaces.
    var keystrokeEfficiency: Double? {
        totalKeystrokeCount > 0
            ? Double(effectiveKeystrokeCount) / Double(totalKeystrokeCount) : nil
    }

    /// 速度（字/分）
    ///
    /// Correct characters per minute, including punctuation.
    var correctCharactersPerMinute: Double? {
        Self.calculateSpeed(correctCharacterCount: correctCharacterCount, elapsedTime: elapsedTime)
    }

    /// 击键（次/秒）
    var keystrokesPerSecond: Double? {
        Self.calculateKeystrokeRate(
            totalKeystrokeCount: totalKeystrokeCount, elapsedTime: elapsedTime)
    }

    /// 码长（键/字）
    ///
    /// Keys still count after the user deletes the text they typed.
    var keystrokesPerCharacter: Double? {
        committedCharacterCount > 0 && totalKeystrokeCount > 0
            ? Double(totalKeystrokeCount) / Double(committedCharacterCount) : nil
    }

    /// 错字数
    ///
    /// Current mismatches and extra characters. Corrected mistakes no longer count.
    var errorCount: Int {
        committedCharacterCount - correctCharacterCount
    }

    /// Returns the share of correct characters, including extra input in the denominator.
    ///
    /// - Parameter scale: Units for a perfect score. Scale before division to preserve rounding ties.
    /// - Returns: The unrounded score, or nil before the first confirmed character.
    func calculateAccuracy(outOf scale: Double = 1) -> Double? {
        guard committedCharacterCount > 0 else { return nil }
        return Double(correctCharacterCount) * scale / Double(committedCharacterCount)
    }

    /// 错误率
    ///
    /// The number of wrong characters divided by the number of characters typed.
    var errorRate: Double? {
        committedCharacterCount > 0 ? Double(errorCount) / Double(committedCharacterCount) : nil
    }

    // MARK: - Shared Calculations

    /// Use the same units for the full attempt and for a chart window.
    nonisolated static func calculateSpeed(correctCharacterCount: Int, elapsedTime: Duration)
        -> Double?
    {
        let seconds = elapsedTime / .seconds(1)
        return seconds > 0 ? Double(correctCharacterCount) * 60 / seconds : nil
    }

    nonisolated static func calculateKeystrokeRate(totalKeystrokeCount: Int, elapsedTime: Duration)
        -> Double?
    {
        let seconds = elapsedTime / .seconds(1)
        return seconds > 0 && totalKeystrokeCount > 0 ? Double(totalKeystrokeCount) / seconds : nil
    }
}
