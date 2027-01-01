import Observation

/// The time and score after each edit, with pauses left out.
struct TypingProgress: Equatable {
    let elapsedTime: Duration
    let correctCharacterCount: Int
}

/// Scores committed text against a fixed passage, one Swift character at a time.
@Observable
final class PracticeSession {
    /// Fires once after the last committed edit has updated every score and IME marker.
    @ObservationIgnored var onCompletion: ((PracticeSession) -> Void)?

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

    /// Positions committed together after a backspace in the IME's marked text.
    private(set) var positionsEditedBeforeCommit: Set<Int> = []

    /// The cursor position in the passage, starting at zero.
    private(set) var cursorPosition = 0

    /// Stores each score without copying the typed text after every edit.
    private(set) var typingProgress: [TypingProgress] = []

    /// Active time of each counted key, including keys that never produce committed text.
    private(set) var keystrokeTimes: [Duration] = []

    // MARK: - Private Properties

    // Swift strings cannot look up a character by integer offset in constant time.
    private let passageCharacters: [Character]
    private var mistakeClassifier = MistakeTermClassifier()
    private var adjustedStartTime: ContinuousClock.Instant?
    private var completionTime: ContinuousClock.Instant?
    private var pauseStartTime: ContinuousClock.Instant?
    private var pendingKeystrokeCount = 0
    private var editedPendingComposition = false
    private var effectiveKeystrokeCount = 0
    private var backspaceCount = 0

    // MARK: - Computed Properties

    var passageCharacterCount: Int {
        passageCharacters.count
    }

    /// Characters counted as errors past the final passage position in the last commit.
    var extraInput: Substring {
        committedText.suffix(max(0, committedCharacterCount - passageCharacterCount))
    }

    /// Shared first-try outcomes for both editors, history and the mistake book.
    var characterResults: CharacterResults {
        CharacterResults(self)
    }

    /// Groups the highlighted mistakes by their final commits, using the passage spelling.
    var mistakeTerms: [MistakeTerm] {
        mistakeClassifier.classify(in: passageCharacters, results: characterResults)
    }

    var isPaused: Bool {
        pauseStartTime != nil
    }

    private(set) var isBackspaceDisabled = false

    /// The first counted key starts the attempt, even while the IME is composing.
    var hasStarted: Bool { adjustedStartTime != nil }

    /// Keeps one editing rule for the whole attempt, including pauses.
    func setBackspaceDisabled(_ disabled: Bool) {
        guard !hasStarted else { return }
        isBackspaceDisabled = disabled
    }

    var isRunning: Bool {
        hasStarted && completionTime == nil && !isPaused
    }

    /// Whether the input has reached the length of a nonempty passage, even with errors.
    var isCompleted: Bool {
        passageCharacterCount > 0 && committedCharacterCount >= passageCharacterCount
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
        discardPendingKeystrokes()
        effectiveKeystrokeCount = 0
        backspaceCount = 0
        committedText = ""
        committedCharacterCount = 0
        correctCharacterCount = 0
        currentCorrectnessByPosition = []
        mistakeClassifier = MistakeTermClassifier()
        positionsEverIncorrect.removeAll()
        positionsEditedBeforeCommit.removeAll()
        typingProgress.removeAll()
        cursorPosition = 0
    }

    // MARK: - Keystroke Tracking

    /// Counts typing keys during composition, before the IME commits any text.
    ///
    /// - Parameters:
    ///   - isBackspace: Whether the key deletes backward.
    ///   - isComposing: Whether the IME had marked text before handling this key.
    ///   - timestamp: When the user pressed the key.
    func recordKeystroke(
        isBackspace: Bool = false, isComposing: Bool = false,
        at timestamp: ContinuousClock.Instant = .now
    ) {
        guard completionTime == nil, !isPaused, !(isBackspace && isBackspaceDisabled) else {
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
            if isComposing { editedPendingComposition = true }
            pendingKeystrokeCount = max(0, pendingKeystrokeCount - 1)
        } else {
            pendingKeystrokeCount += 1
        }
    }

    /// A cleared preedit has no effective keys left, but retyping at the same position
    /// still counts as an edit until the next commit or an explicit cancellation.
    func finishUnmarkedKey() {
        pendingKeystrokeCount = 0
    }

    /// Clears both pending keystrokes and the edit marker on commit, cancellation or retry.
    func discardPendingKeystrokes() {
        pendingKeystrokeCount = 0
        editedPendingComposition = false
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
        replaceCommittedSuffix(
            removing: committedCharacterCount, with: newText, unchangedTrailingCount: nil,
            at: timestamp)
    }

    /// Scores a confirmed edit without scanning the untouched prefix.
    ///
    /// - Parameters:
    ///   - removedCharacterCount: Swift characters to remove from the end of the input.
    ///   - replacement: Confirmed text after the unchanged prefix, empty for a deletion.
    ///   - unchangedTrailingCount: Untouched characters included at the end of the replacement.
    ///     Pass nil for a text snapshot with no known edit boundaries.
    ///   - timestamp: When the edit was confirmed.
    func replaceCommittedSuffix(
        removing removedCharacterCount: Int, with replacement: String,
        unchangedTrailingCount: Int? = 0,
        at timestamp: ContinuousClock.Instant = .now
    ) {
        guard !isCompleted, !isPaused else {
            return
        }
        precondition((0...committedCharacterCount).contains(removedCharacterCount))
        // An appended accent or emoji modifier can join the character before the edit.
        let previousSuffix = Array(committedText.suffix(removedCharacterCount + 1))
        let prefixCount = committedCharacterCount - previousSuffix.count
        let updatedSuffix: [Character]
        if removedCharacterCount == committedCharacterCount {
            committedText = replacement
            updatedSuffix = Array(replacement)
        } else {
            updatedSuffix = Array(String(previousSuffix[0]) + replacement)
            committedText.removeLast(removedCharacterCount)
            committedText.append(contentsOf: replacement)
        }
        let newCount = prefixCount + updatedSuffix.count
        let changedRange = changedCharacterRange(
            replacing: previousSuffix, with: updatedSuffix, at: prefixCount)
        let committedRange = confirmedRange(
            removing: removedCharacterCount, trailingCount: unchangedTrailingCount,
            changedRange: changedRange, newCount: newCount)
        mistakeClassifier.recordCommit(in: committedRange, totalCount: newCount)
        guard previousSuffix != updatedSuffix else {
            // Clearing the preedit can leave the document unchanged with no confirmed text.
            if !committedRange.isEmpty {
                scorePendingKeystrokes(in: changedRange, committedRange: committedRange)
            }
            cursorPosition = currentCorrectnessByPosition.count
            return
        }
        if adjustedStartTime == nil {
            adjustedStartTime = timestamp
        }
        committedCharacterCount = newCount
        updateCharacterCorrectness(from: prefixCount, with: updatedSuffix)
        cursorPosition = currentCorrectnessByPosition.count
        scorePendingKeystrokes(in: changedRange, committedRange: committedRange)
        if let adjustedStartTime {
            let progress = TypingProgress(
                elapsedTime: adjustedStartTime.duration(to: timestamp),
                correctCharacterCount: correctCharacterCount)
            typingProgress.append(progress)
        }
        if isCompleted {
            completionTime = timestamp
            onCompletion?(self)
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
        let position = min(max(0, characterPosition), currentCorrectnessByPosition.count)
        if position != cursorPosition {
            editedPendingComposition = false
            cursorPosition = position
        }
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

    /// Finds the smallest changed run when only the old and new text are available.
    private func changedCharacterRange(
        replacing previousSuffix: [Character], with updatedSuffix: [Character], at start: Int
    ) -> Range<Int> {
        let prefixLength = zip(previousSuffix, updatedSuffix).prefix(while: ==).count
        let oldEnd = previousSuffix.dropFirst(prefixLength).reversed()
        let newEnd = updatedSuffix.dropFirst(prefixLength).reversed()
        let suffixLength = zip(oldEnd, newEnd).prefix(while: ==).count
        return (start + prefixLength)..<(start + updatedSuffix.count - suffixLength)
    }

    /// Identical neighbors can hide the insertion point in a diff. Prefer the editor's
    /// boundaries, extending left if a combining mark joined the preceding character.
    private func confirmedRange(
        removing removedCount: Int, trailingCount: Int?, changedRange: Range<Int>, newCount: Int
    ) -> Range<Int> {
        let start = min(committedCharacterCount - removedCount, changedRange.lowerBound)
        guard let trailingCount, (0...removedCount).contains(trailingCount),
            start <= newCount - trailingCount
        else { return changedRange }
        return start..<(newCount - trailingCount)
    }

    /// Mark the whole composition, but credit keystrokes only for characters that changed.
    private func scorePendingKeystrokes(in changedRange: Range<Int>, committedRange: Range<Int>) {
        guard pendingKeystrokeCount > 0 || editedPendingComposition else {
            return
        }
        if editedPendingComposition {
            positionsEditedBeforeCommit.formUnion(
                committedRange.clamped(to: 0..<passageCharacterCount))
        }
        if !changedRange.isEmpty,
            changedRange.upperBound <= currentCorrectnessByPosition.count,
            currentCorrectnessByPosition[changedRange].allSatisfy(\.self)
        {
            effectiveKeystrokeCount += pendingKeystrokeCount
        }
        discardPendingKeystrokes()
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
