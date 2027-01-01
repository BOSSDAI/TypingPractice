import Foundation

/// The numeric result and public source details that survive the exercise.
struct PracticeAttempt {
    let source: Passage.Source
    let title: String?
    let passageLength: Int
    let isShuffled: Bool
    let isBackspaceDisabled: Bool
    let statistics: PracticeStatistics
    let correctedCount: Int
    let editedBeforeCommitCount: Int
}

extension PracticeAttempt {
    /// Capture the final statistics and public metadata without retaining the passage or input.
    init(completed session: PracticeSession) {
        let counts = session.characterResults.counts
        self.init(
            source: session.passage.source, title: session.passage.metadata?.title,
            passageLength: session.passageCharacterCount, isShuffled: session.passage.isShuffled,
            isBackspaceDisabled: session.isBackspaceDisabled,
            statistics: session.makeStatisticsSnapshot(),
            correctedCount: counts[.corrected, default: 0],
            editedBeforeCommitCount: counts[.editedBeforeCommit, default: 0])
    }
}

/// The row ID breaks ties when two exercises finish in the same millisecond.
struct HistoryEntry: Identifiable {
    let id: Int64
    let completedAt: Date
    let attempt: PracticeAttempt
}

/// Daily counters for an editing rule once the individual attempts expire.
struct PracticeDay {
    let start: Date
    let isBackspaceDisabled: Bool
    let attempts: Int
    let statistics: PracticeStatistics
    let corrections: Int
}
