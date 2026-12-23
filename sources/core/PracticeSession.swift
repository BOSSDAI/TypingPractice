import Observation

/// Scores committed text against a fixed passage, one Swift character at a time.
@Observable
final class PracticeSession {
    /// The reference text shared by all attempts in this session.
    let passage: String

    /// The latest committed editor contents, excluding active IME composition.
    private(set) var input = ""

    /// One result per position shared by the input and passage. A match is `true`.
    private(set) var matches: [Bool] = []

    /// Character offset in the passage. The end position hides the pointer on completion.
    private(set) var cursor = 0

    /// Number of characters that match the passage at the same position.
    var correct: Int { matches.count { $0 } }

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

    /// Rescores the attempt and moves the cursor to the end of the compared text.
    /// A completed attempt ignores further edits until `retry()`.
    ///
    /// - Parameter committedText: The full editor contents after an edit, including
    ///   any deletions or replacements and excluding unconfirmed IME text.
    func update(committedText: String) {
        guard !isComplete else { return }
        input = committedText
        matches = zip(passage, input).map { $0 == $1 }
        cursor = matches.count
    }

    /// Moves the reference pointer without changing the score.
    ///
    /// - Parameter position: A zero-based Swift character offset, clamped to the
    ///   compared text. Convert AppKit UTF-16 offsets before calling this method.
    func moveCursor(to position: Int) {
        guard !isComplete else { return }
        cursor = min(max(0, position), matches.count)
    }

    /// Clears the input, score, and cursor while keeping the same passage.
    func retry() {
        input = ""
        matches = []
        cursor = 0
    }
}
