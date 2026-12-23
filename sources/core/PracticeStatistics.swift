/// One attempt's metrics. Undefined rates stay nil until there is enough input.
struct PracticeStatistics {
    let elapsed: Duration
    let keys: Int
    /// Cumulative keys for fully correct commits, excluding erased composition codes.
    let effectiveKeys: Int
    let backspaces: Int

    /// Fraction of all observed keys credited to correct commits, including backspaces in the total.
    var keyEfficiency: Double? {
        keys > 0 ? Double(effectiveKeys) / Double(keys) : nil
    }
    let characters: Int
    let correct: Int

    private var seconds: Double { elapsed / .seconds(1) }

    /// Correct characters per minute, including punctuation.
    var speed: Double? {
        seconds > 0 ? Double(correct) * 60 / seconds : nil
    }

    var keysPerSecond: Double? {
        seconds > 0 && keys > 0 ? Double(keys) / seconds : nil
    }

    /// Corrections retain their keystrokes even when the corresponding text is deleted.
    var codeLength: Double? {
        characters > 0 && keys > 0 ? Double(keys) / Double(characters) : nil
    }

    var errors: Int { characters - correct }

    var errorRate: Double? {
        characters > 0 ? Double(errors) / Double(characters) : nil
    }
}
