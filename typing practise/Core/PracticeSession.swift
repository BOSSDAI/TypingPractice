import Observation

/// Scores committed text against a fixed passage, one Swift character at a time.
@Observable
final class PracticeSession {
    /// The reference text shared by all attempts in this session.
    let passage: String
    /// The latest committed editor contents, excluding active IME composition.
    private(set) var input = ""
    private(set) var correct = 0

    /// Creates an empty attempt.
    ///
    /// - Parameter passage: The text to copy, including punctuation and whitespace.
    init(passage: String) {
        self.passage = passage
    }

    /// Whether the input has reached the length of a nonempty passage, even with errors.
    var isComplete: Bool {
        !passage.isEmpty && input.count >= passage.count
    }

    /// Fraction of correct input characters, or `nil` before any text is committed.
    /// Extra characters in the final commit count as errors.
    var accuracy: Double? {
        input.isEmpty ? nil : Double(correct) / Double(input.count)
    }

    /// Rescores the attempt.
    /// A completed attempt ignores further edits until `retry()`.
    ///
    /// - Parameter committedText: The full editor contents after an edit, including
    ///   any deletions or replacements and excluding unconfirmed IME text.
    func update(committedText: String) {
        guard !isComplete else { return }
        input = committedText
        correct = zip(passage, input).count { $0 == $1 }
    }

    /// Clears the input and score while keeping the same passage.
    func retry() {
        input = ""
        correct = 0
    }
}
