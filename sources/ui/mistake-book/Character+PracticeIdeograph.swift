extension Character {
    /// The book accepts the same Han characters from manual entry and post-practice review.
    nonisolated var isPracticeIdeograph: Bool {
        unicodeScalars.first?.properties.isUnifiedIdeograph == true || self == "〇"
    }
}
