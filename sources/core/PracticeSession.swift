import Observation

/// The time and score after each edit, with pauses left out.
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
    let passageCharacterCount: Int

    /// Text the user has confirmed. This leaves out any text still being edited in the IME.
    private(set) var committedText = ""

    /// Include extra characters in the final commit, even beyond the passage.
    private(set) var committedCharacterCount = 0

    /// Number of characters that match the passage at the same position.
    private(set) var correctCharacterCount = 0

    /// Each entry is `true` if the typed character matches the passage at that position.
    private(set) var currentCorrectnessByPosition: [Bool] = []

    /// Positions where the user made a mistake, even if they later deleted the character.
    private(set) var positionsEverIncorrect: Set<Int> = []

    /// The cursor position in the passage, starting at zero.
    private(set) var cursorPosition = 0

    /// Stores each score without copying the typed text after every edit.
    private(set) var typingProgress: [TypingProgress] = []

    /// Active time of each counted key, including keys that never produce committed text.
    private(set) var keystrokeTimes: [Duration] = []

    // MARK: - Private Properties

    private var adjustedStartTime: ContinuousClock.Instant?
    private var completionTime: ContinuousClock.Instant?
    private var pauseStartTime: ContinuousClock.Instant?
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
        passageCharacterCount > 0 && committedCharacterCount >= passageCharacterCount
    }

    /// The fraction of correct characters, or `nil` when the input is empty.
    ///
    /// Extra characters in the final commit count as errors.
    var characterAccuracy: Double? {
        committedCharacterCount > 0
            ? Double(correctCharacterCount) / Double(committedCharacterCount) : nil
    }

    // MARK: - Initialization

    /// Keeps the same passage and source on retry. The timer starts when the user types.
    ///
    /// - Parameter passage: The text and source details to use for every attempt.
    init(passage: Passage) {
        self.passage = passage
        passageCharacterCount = passage.characterCount
    }

    /// Prepares plain text from the clipboard, editor, or built-in collection for practice.
    ///
    /// - Parameter passageText: The raw text before line cleanup and Simplified Chinese conversion.
    convenience init(passageText: String) {
        self.init(passage: Passage(text: passageText))
    }

    // MARK: - Session Control

    /// Move the start time forward by the length of the pause.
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
        keystrokeTimes.removeAll()
        pendingKeystrokeCount = 0
        effectiveKeystrokeCount = 0
        backspaceCount = 0
        committedText = ""
        committedCharacterCount = 0
        correctCharacterCount = 0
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
        if let adjustedStartTime {
            keystrokeTimes.append(adjustedStartTime.duration(to: timestamp))
        } else {
            adjustedStartTime = timestamp
            keystrokeTimes.append(.zero)
        }
        if isBackspace {
            backspaceCount += 1
            pendingKeystrokeCount = max(0, pendingKeystrokeCount - 1)
        } else {
            pendingKeystrokeCount += 1
        }
    }

    /// Clears pending keystrokes without changing the total key count.
    func discardPendingKeystrokes() {
        pendingKeystrokeCount = 0
    }

    // MARK: - Text Editing

    /// Updates the score and moves the cursor to the end of the text just compared.
    ///
    /// A completed attempt ignores further edits until `restartAttempt()`.
    ///
    /// - Parameter newText: The full text after the edit, including any changes or deletions.
    ///   Leave out text the user has not yet confirmed in the IME.
    /// - Parameter timestamp: The edit time. It starts the timer if no key was recorded.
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
    /// - Parameter characterPosition: The cursor position in Swift characters, starting at zero.
    ///   The cursor stops at the end of the compared text. Convert AppKit UTF-16 offsets first.
    func movePassageCursor(to characterPosition: Int) {
        guard !isCompleted, !isPaused else {
            return
        }
        cursorPosition = min(max(0, characterPosition), currentCorrectnessByPosition.count)
    }

    // MARK: - Edit Scoring

    /// Checks each character again and keeps track of earlier mistakes.
    private func updateCharacterCorrectness() {
        currentCorrectnessByPosition = zip(passage.text, committedText).map(==)
        let incorrectPositions = currentCorrectnessByPosition.indices.filter {
            !currentCorrectnessByPosition[$0]
        }
        committedCharacterCount = committedText.count
        correctCharacterCount = currentCorrectnessByPosition.count - incorrectPositions.count
        positionsEverIncorrect.formUnion(incorrectPositions)
    }

    /// Counts pending keys as effective only if all the new or replaced text is correct.
    /// Deleting text clears the pending keys without adding to the effective count.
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

    /// Skip the common prefix before checking the end so repeated characters
    /// cannot count twice.
    ///
    /// - Parameter previousText: The committed text immediately before this edit.
    /// - Returns: Character offsets in the new text, or an empty range for a deletion.
    private func changedCharacterRange(from previousText: String) -> Range<Int> {
        let prefixLength = zip(previousText, committedText).prefix(while: ==).count
        let previousRemainder = previousText.dropFirst(prefixLength)
        let currentRemainder = committedText.dropFirst(prefixLength)
        let suffixLength = zip(previousRemainder.reversed(), currentRemainder.reversed())
            .prefix(while: ==).count
        return prefixLength..<(committedCharacterCount - suffixLength)
    }

    // MARK: - Statistics

    /// Uses the same clock during practice and when calculating the final results.
    func makeStatisticsSnapshot(at timestamp: ContinuousClock.Instant = .now) -> PracticeStatistics
    {
        PracticeStatistics(
            elapsedTime: adjustedStartTime?.duration(
                to: completionTime ?? pauseStartTime ?? timestamp)
                ?? .zero,
            totalKeystrokeCount: keystrokeTimes.count,
            effectiveKeystrokeCount: effectiveKeystrokeCount,
            backspaceCount: backspaceCount,
            committedCharacterCount: committedCharacterCount,
            correctCharacterCount: correctCharacterCount
        )
    }
}
