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

    // Swift strings cannot look up a character by integer offset in constant time.
    private let passageCharacters: [Character]
    private var adjustedStartTime: ContinuousClock.Instant?
    private var completionTime: ContinuousClock.Instant?
    private var pauseStartTime: ContinuousClock.Instant?
    private var pendingKeystrokeCount = 0
    private var effectiveKeystrokeCount = 0
    private var backspaceCount = 0

    // MARK: - Computed Properties

    var passageCharacterCount: Int {
        passageCharacters.count
    }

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
        passageCharacters = Array(passage.text)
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
        replaceCommittedSuffix(removing: committedCharacterCount, with: newText, at: timestamp)
    }

    /// Scores a confirmed edit without scanning the untouched prefix.
    ///
    /// - Parameters:
    ///   - count: Number of Swift characters removed from the end of the previous input.
    ///   - replacement: Confirmed text after the unchanged prefix, empty for a deletion.
    ///   - timestamp: When the edit was confirmed.
    func replaceCommittedSuffix(
        removing count: Int, with replacement: String, at timestamp: ContinuousClock.Instant = .now
    ) {
        guard !isCompleted, !isPaused else {
            return
        }
        precondition((0...committedCharacterCount).contains(count))
        // An appended accent or emoji modifier can join the character before the edit.
        let previous = Array(committedText.suffix(count + 1))
        let prefixCount = committedCharacterCount - previous.count
        let updated: [Character]
        if count == committedCharacterCount {
            committedText = replacement
            updated = Array(replacement)
        } else {
            updated = Array(String(previous[0]) + replacement)
            committedText.removeLast(count)
            committedText.append(contentsOf: replacement)
        }
        guard previous != updated else {
            cursorPosition = currentCorrectnessByPosition.count
            return
        }
        if adjustedStartTime == nil {
            adjustedStartTime = timestamp
        }
        committedCharacterCount = prefixCount + updated.count
        updateCharacterCorrectness(from: prefixCount, with: updated)
        cursorPosition = currentCorrectnessByPosition.count
        scorePendingKeystrokes(replacing: previous, with: updated, at: prefixCount)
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

    /// Recheck shifted characters after an insertion or deletion, preserving past mistakes.
    private func updateCharacterCorrectness(from start: Int, with characters: [Character]) {
        let firstPosition = min(start, passageCharacterCount)
        let removedCorrectCount = currentCorrectnessByPosition[firstPosition...].count { $0 }
        let matches = zip(passageCharacters[firstPosition...], characters).map(==)
        let mistakes = matches.indices.filter { !matches[$0] }
        currentCorrectnessByPosition.replaceSubrange(firstPosition..., with: matches)
        correctCharacterCount += matches.count - mistakes.count - removedCorrectCount
        positionsEverIncorrect.formUnion(mistakes.lazy.map { firstPosition + $0 })
    }

    /// Credit only the changed characters, excluding any unchanged text on either side.
    private func scorePendingKeystrokes(
        replacing previous: [Character], with updated: [Character], at start: Int
    ) {
        guard pendingKeystrokeCount > 0 else {
            return
        }
        let prefixLength = zip(previous, updated).prefix(while: ==).count
        let oldEnd = previous.dropFirst(prefixLength).reversed()
        let newEnd = updated.dropFirst(prefixLength).reversed()
        let suffixLength = zip(oldEnd, newEnd).prefix(while: ==).count
        let changedRange = (start + prefixLength)..<(committedCharacterCount - suffixLength)
        if !changedRange.isEmpty,
            changedRange.upperBound <= currentCorrectnessByPosition.count,
            currentCorrectnessByPosition[changedRange].allSatisfy(\.self)
        {
            effectiveKeystrokeCount += pendingKeystrokeCount
        }
        pendingKeystrokeCount = 0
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
