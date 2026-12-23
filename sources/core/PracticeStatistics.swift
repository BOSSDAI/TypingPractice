/// One attempt's metrics. Undefined rates stay nil until there is enough input.
struct PracticeStatistics {
    // MARK: - Stored Properties

    /// 用时
    ///
    /// Active practice time, excluding pauses.
    let elapsedTime: Duration

    /// 总击键
    ///
    /// Includes backspaces and keystrokes from canceled compositions.
    let totalKeystrokeCount: Int

    /// 有效击键
    ///
    /// Cumulative keys for fully correct commits, excluding erased composition codes.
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
    /// Fraction of all observed keys credited to correct commits, including backspaces in the total.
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
        elapsedSeconds > 0 && totalKeystrokeCount > 0
            ? Double(totalKeystrokeCount) / elapsedSeconds : nil
    }

    /// 码长（键/字）
    ///
    /// Corrections retain their keystrokes even when the corresponding text is deleted.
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

    /// 错误率
    ///
    /// Fraction of committed characters that are currently incorrect.
    var errorRate: Double? {
        committedCharacterCount > 0 ? Double(errorCount) / Double(committedCharacterCount) : nil
    }

    /// 用时（秒）
    private var elapsedSeconds: Double {
        elapsedTime / .seconds(1)
    }

    // MARK: - Shared Calculations

    /// The live display and the completed attempt's graph use the same running average.
    static func calculateSpeed(correctCharacterCount: Int, elapsedTime: Duration) -> Double? {
        let seconds = elapsedTime / .seconds(1)
        return seconds > 0 ? Double(correctCharacterCount) * 60 / seconds : nil
    }
}
