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

    /// The reference text shared by all attempts in this session.
    let referenceText: String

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
        !referenceText.isEmpty && committedText.count >= referenceText.count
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

    init(referenceText: String) {
        self.referenceText = Self.normalizePassage(referenceText)
    }

    /// Each line break requires one Return. Preserve spacing within nonblank lines.
    static func normalizePassage(_ text: String) -> String {
        text.split(whereSeparator: \.isNewline)
            .filter { !$0.allSatisfy(\.isWhitespace) }
            .joined(separator: "\n")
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
        currentCorrectnessByPosition = zip(referenceText, committedText).map {
            $0 == $1
        }
        positionsEverIncorrect.formUnion(
            currentCorrectnessByPosition.indices.filter {
                !currentCorrectnessByPosition[$0]
            })
        if pendingKeystrokeCount > 0 && committedText != previousText {
            // An IME commit can produce a whole phrase. Only score the changed range.
            let commonPrefixLength = zip(previousText, committedText).prefix {
                $0 == $1
            }.count
            let commonSuffixLength = zip(
                previousText.dropFirst(commonPrefixLength).reversed(),
                committedText.dropFirst(commonPrefixLength).reversed()
            )
            .prefix {
                $0 == $1
            }.count
            let changedRangeEnd = committedText.count - commonSuffixLength
            if commonPrefixLength < changedRangeEnd,
                changedRangeEnd <= currentCorrectnessByPosition.count,
                currentCorrectnessByPosition[commonPrefixLength..<changedRangeEnd].allSatisfy({
                    $0
                }
                )
            {
                effectiveKeystrokeCount += pendingKeystrokeCount
            }
            pendingKeystrokeCount = 0
        }
        cursorPosition = currentCorrectnessByPosition.count
        if newText != previousText, let adjustedStartTime {
            typingProgress.append(
                TypingProgress(
                    elapsedTime: adjustedStartTime.duration(to: timestamp),
                    correctCharacterCount: correctCharacterCount))
        }
        if isCompleted {
            completionTime = timestamp
        }
    }

    /// Moves the reference pointer without changing the score.
    ///
    /// - Parameter characterPosition: A zero-based Swift character offset, clamped to the
    ///   compared text. Convert AppKit UTF-16 offsets before calling this method.
    func movePassageCursor(to characterPosition: Int) {
        guard !isCompleted, !isPaused else {
            return
        }
        cursorPosition = min(max(0, characterPosition), currentCorrectnessByPosition.count)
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
