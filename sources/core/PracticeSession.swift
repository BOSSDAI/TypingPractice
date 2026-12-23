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

    /// Passage positions that were incorrect at least once, retained across deletions.
    private(set) var mistakePositions: Set<Int> = []

    /// The zero-based character offset of the insertion point in the passage.
    private(set) var cursor = 0

    private var start: ContinuousClock.Instant?
    private var finish: ContinuousClock.Instant?
    private var pausedAt: ContinuousClock.Instant?
    private var keyCount = 0
    private var pendingKeys = 0
    private var effectiveKeys = 0
    private var backspaces = 0

    var isPaused: Bool { pausedAt != nil }
    var isRunning: Bool { start != nil && finish == nil && !isPaused }

    /// Shift the start by each pause so elapsed time excludes all breaks.
    func togglePause(at now: ContinuousClock.Instant = .now) {
        guard let start, finish == nil else { return }
        if let pausedAt {
            self.start = start.advanced(by: pausedAt.duration(to: now))
            self.pausedAt = nil
        } else {
            pausedAt = now
        }
    }

    /// Counts typing keys during composition, before the IME commits any text.
    func recordKey(isBackspace: Bool = false, at now: ContinuousClock.Instant = .now) {
        guard finish == nil, !isPaused else { return }
        if start == nil { start = now }
        keyCount += 1
        if isBackspace {
            backspaces += 1
            pendingKeys = max(0, pendingKeys - 1)
        } else {
            pendingKeys += 1
        }
    }

    /// Discards uncommitted codes without changing the total number of observed keys.
    func cancelComposition() {
        pendingKeys = 0
    }

    /// Returns a snapshot using the same monotonic clock for live and final results.
    func statistics(at now: ContinuousClock.Instant = .now) -> PracticeStatistics {
        PracticeStatistics(
            elapsed: start?.duration(to: finish ?? pausedAt ?? now) ?? .zero,
            keys: keyCount, effectiveKeys: effectiveKeys, backspaces: backspaces,
            characters: input.count, correct: correct
        )
    }

    /// Number of characters that match the passage at the same position.
    var correct: Int { matches.count { $0 } }

    /// Joins lines without inserting spaces. Existing spaces and punctuation still count.
    init(passage: String) {
        self.passage = passage.filter { !$0.isNewline }
    }

    /// Whether the input has reached the length of a nonempty passage, even with errors.
    var isComplete: Bool {
        !passage.isEmpty && input.count >= passage.count
    }

    /// The fraction of correct characters, or `nil` when the input is empty.
    ///
    /// Extra characters in the final commit count as errors.
    var accuracy: Double? {
        input.isEmpty ? nil : Double(correct) / Double(input.count)
    }

    /// Rescores the attempt and moves the cursor to the end of the compared text.
    ///
    /// A completed attempt ignores further edits until `retry()`.
    ///
    /// - Parameter committedText: The full editor contents after an edit, including
    ///   any deletions or replacements and excluding unconfirmed IME text.
    /// - Parameter now: The edit timestamp, also used when no initial key was observed.
    func update(committedText: String, at now: ContinuousClock.Instant = .now) {
        guard !isComplete, !isPaused else { return }
        if start == nil && !committedText.isEmpty { start = now }
        let previous = input
        input = committedText
        matches = zip(passage, input).map { $0 == $1 }
        mistakePositions.formUnion(matches.indices.filter { !matches[$0] })
        if pendingKeys > 0 && input != previous {
            // An IME commit can produce a whole phrase. Only score the changed range.
            let prefix = zip(previous, input).prefix { $0 == $1 }.count
            let tail = zip(
                previous.dropFirst(prefix).reversed(), input.dropFirst(prefix).reversed()
            )
            .prefix { $0 == $1 }.count
            let end = input.count - tail
            if prefix < end, end <= matches.count, matches[prefix..<end].allSatisfy({ $0 }) {
                effectiveKeys += pendingKeys
            }
            pendingKeys = 0
        }
        cursor = matches.count
        if isComplete { finish = now }
    }

    /// Moves the reference pointer without changing the score.
    ///
    /// - Parameter position: A zero-based Swift character offset, clamped to the
    ///   compared text. Convert AppKit UTF-16 offsets before calling this method.
    func moveCursor(to position: Int) {
        guard !isComplete, !isPaused else { return }
        cursor = min(max(0, position), matches.count)
    }

    /// Clears the input, score, and cursor while keeping the same passage.
    func retry() {
        pausedAt = nil
        start = nil
        finish = nil
        keyCount = 0
        pendingKeys = 0
        effectiveKeys = 0
        backspaces = 0
        input = ""
        matches = []
        mistakePositions.removeAll()
        cursor = 0
    }
}
