import Observation

/// The score after a committed edit, measured in active practice time.
struct TypingProgress: Equatable {
    let elapsedTime: Duration
    let correctCharacterCount: Int
}

/// Scores committed text against a fixed passage, one Swift character at a time.
@Observable
final class PracticeSession {
    // MARK: - Stored Properties

    /// The passage and its source stay the same across attempts.
    let passage: Passage

    /// The latest committed editor contents, excluding active IME composition.
    private(set) var committedText = ""

    /// One result per position shared by the input and passage. A match is `true`.
    private(set) var currentCorrectnessByPosition: [Bool] = []

    /// Passage positions that were incorrect at least once, retained across deletions.
    private(set) var positionsEverIncorrect: Set<Int> = []

    /// The zero-based character offset of the insertion point in the passage.
    private(set) var cursorPosition = 0

    /// Retains scores for the current attempt without keeping copies of the typed text.
    private(set) var typingProgress: [TypingProgress] = []

    // MARK: - Private Properties

    private var adjustedStartTime: ContinuousClock.Instant?
    private var completionTime: ContinuousClock.Instant?
    private var pauseStartTime: ContinuousClock.Instant?
    private var totalKeystrokeCount = 0
    private var pendingKeystrokeCount = 0
    private var effectiveKeystrokeCount = 0
    private var backspaceCount = 0

    // MARK: - Computed Properties

    var isPaused: Bool {
        pauseStartTime != nil
    }

    var isRunning: Bool {
        adjustedStartTime != nil && completionTime == nil && !isPaused
    }

    /// Whether the input has reached the length of a nonempty passage, even with errors.
    var isCompleted: Bool {
        !passage.text.isEmpty && committedText.count >= passage.characterCount
    }

    /// Number of characters that match the passage at the same position.
    var correctCharacterCount: Int {
        currentCorrectnessByPosition.count {
            $0
        }
    }

    /// The fraction of correct characters, or `nil` when the input is empty.
    ///
    /// Extra characters in the final commit count as errors.
    var characterAccuracy: Double? {
        committedText.isEmpty ? nil : Double(correctCharacterCount) / Double(committedText.count)
    }

    // MARK: - Initialization

    /// Keeps the prepared passage and its source across retries. Timing starts with input.
    ///
    /// - Parameter passage: The prepared text and any attribution shared by all attempts.
    init(passage: Passage) {
        self.passage = passage
    }

    /// Prepares plain text from the clipboard, editor, or built-in collection for practice.
    ///
    /// - Parameter passageText: The raw text before line cleanup and Simplified Chinese conversion.
    convenience init(passageText: String) {
        self.init(passage: Passage(text: passageText))
    }

    // MARK: - Session Control

    /// Shift the start by each pause so elapsed time excludes all breaks.
    func togglePause(at timestamp: ContinuousClock.Instant = .now) {
        guard let adjustedStartTime, completionTime == nil else {
            return
        }
        if let pauseStartTime {
            self.adjustedStartTime = adjustedStartTime.advanced(
                by: pauseStartTime.duration(to: timestamp))
            self.pauseStartTime = nil
        } else {
            pauseStartTime = timestamp
        }
    }

    /// Clears the input, score, and cursor while keeping the same passage.
    func restartAttempt() {
        pauseStartTime = nil
        adjustedStartTime = nil
        completionTime = nil
        totalKeystrokeCount = 0
        pendingKeystrokeCount = 0
        effectiveKeystrokeCount = 0
        backspaceCount = 0
        committedText = ""
        currentCorrectnessByPosition = []
        positionsEverIncorrect.removeAll()
        typingProgress.removeAll()
        cursorPosition = 0
    }

    // MARK: - Keystroke Tracking

    /// Counts typing keys during composition, before the IME commits any text.
    func recordKeystroke(isBackspace: Bool = false, at timestamp: ContinuousClock.Instant = .now) {
        guard completionTime == nil, !isPaused else {
            return
        }
        if adjustedStartTime == nil {
            adjustedStartTime = timestamp
        }
        totalKeystrokeCount += 1
        if isBackspace {
            backspaceCount += 1
            pendingKeystrokeCount = max(0, pendingKeystrokeCount - 1)
        } else {
            pendingKeystrokeCount += 1
        }
    }

    /// Discards uncommitted codes without changing the total number of observed keys.
    func discardPendingKeystrokes() {
        pendingKeystrokeCount = 0
    }

    // MARK: - Text Editing

    /// Rescores the attempt and moves the cursor to the end of the compared text.
    ///
    /// A completed attempt ignores further edits until `restartAttempt()`.
    ///
    /// - Parameter newText: The full editor contents after an edit, including
    ///   any deletions or replacements and excluding unconfirmed IME text.
    /// - Parameter timestamp: The edit timestamp, also used when no initial key was observed.
    func updateCommittedText(_ newText: String, at timestamp: ContinuousClock.Instant = .now) {
        guard !isCompleted, !isPaused else {
            return
        }
        if adjustedStartTime == nil && !newText.isEmpty {
            adjustedStartTime = timestamp
        }
        let previousText = committedText
        committedText = newText
        updateCharacterCorrectness()
        cursorPosition = currentCorrectnessByPosition.count

        guard newText != previousText else {
            return
        }
        scorePendingKeystrokes(previousText: previousText)
        if let adjustedStartTime {
            let progress = TypingProgress(
                elapsedTime: adjustedStartTime.duration(to: timestamp),
                correctCharacterCount: correctCharacterCount)
            typingProgress.append(progress)
        }
        if isCompleted {
            completionTime = timestamp
        }
    }

    /// Moves the passage cursor without changing the score.
    ///
    /// - Parameter characterPosition: A zero-based Swift character offset, clamped to the
    ///   compared text. Convert AppKit UTF-16 offsets before calling this method.
    func movePassageCursor(to characterPosition: Int) {
        guard !isCompleted, !isPaused else {
            return
        }
        cursorPosition = min(max(0, characterPosition), currentCorrectnessByPosition.count)
    }

    // MARK: - Edit Scoring

    /// Recomputes current matches while retaining errors from earlier edits.
    private func updateCharacterCorrectness() {
        currentCorrectnessByPosition = zip(passage.text, committedText).map(==)
        let incorrectPositions = currentCorrectnessByPosition.indices.filter {
            !currentCorrectnessByPosition[$0]
        }
        positionsEverIncorrect.formUnion(incorrectPositions)
    }

    /// Credits the pending keys only when the entire inserted or replaced phrase is correct.
    /// A deletion consumes the pending keys without earning credit.
    ///
    /// - Parameter previousText: The committed text immediately before this edit.
    private func scorePendingKeystrokes(previousText: String) {
        guard pendingKeystrokeCount > 0 else {
            return
        }
        let changedRange = changedCharacterRange(from: previousText)
        if !changedRange.isEmpty,
            changedRange.upperBound <= currentCorrectnessByPosition.count,
            currentCorrectnessByPosition[changedRange].allSatisfy(\.self)
        {
            effectiveKeystrokeCount += pendingKeystrokeCount
        }
        pendingKeystrokeCount = 0
    }

    /// Excludes the common prefix before comparing suffixes so repeated characters
    /// cannot count toward both ends of the edit.
    ///
    /// - Parameter previousText: The committed text immediately before this edit.
    /// - Returns: Character offsets in the new text, or an empty range for a deletion.
    private func changedCharacterRange(from previousText: String) -> Range<Int> {
        let prefixLength = zip(previousText, committedText).prefix(while: ==).count
        let previousRemainder = previousText.dropFirst(prefixLength)
        let currentRemainder = committedText.dropFirst(prefixLength)
        let suffixLength = zip(previousRemainder.reversed(), currentRemainder.reversed())
            .prefix(while: ==).count
        return prefixLength..<(committedText.count - suffixLength)
    }

    // MARK: - Statistics

    /// Returns a snapshot using the same monotonic clock for live and final results.
    func makeStatisticsSnapshot(at timestamp: ContinuousClock.Instant = .now) -> PracticeStatistics
    {
        PracticeStatistics(
            elapsedTime: adjustedStartTime?.duration(
                to: completionTime ?? pauseStartTime ?? timestamp)
                ?? .zero,
            totalKeystrokeCount: totalKeystrokeCount,
            effectiveKeystrokeCount: effectiveKeystrokeCount,
            backspaceCount: backspaceCount,
            committedCharacterCount: committedText.count,
            correctCharacterCount: correctCharacterCount
        )
    }
}
