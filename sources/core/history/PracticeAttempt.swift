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

/// The row ID breaks ties when two exercises finish in the same millisecond.
struct HistoryEntry: Identifiable {
    let id: Int64
    let completedAt: Date
    let attempt: PracticeAttempt
}
